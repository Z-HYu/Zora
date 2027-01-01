import { expect, spyOn, test } from 'bun:test';
import { unlinkSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { AgentRunner } from '../../src/agent/runner';
import { EventBus } from '../../src/events/bus';
import type { ZoraEvent } from '../../src/events/protocol';
import { getWorkspaceRoot } from '../../src/host';
import { DEFAULT_REQUEST_STYLES } from '../../src/models/adapters/request-style';
import { providerStream } from './fixtures/provider-streams';
import { DEFAULT_CAPABILITY, type ModelProvider } from '../../src/models/capability';
import { OpenAICompatibleBackend } from '../../src/models/openai';
import { modelRouter } from '../../src/models/router';

function chatStream(...deltas: object[]) {
  const frames = deltas.map((delta) => JSON.stringify({ choices: [{ index: 0, delta }] }));
  const finish = deltas.some((delta) => 'tool_calls' in delta) ? 'tool_calls' : 'stop';
  frames.push(JSON.stringify({ choices: [{ index: 0, delta: {}, finish_reason: finish }] }));
  return new Response([...frames, '[DONE]'].map((data) => `data: ${data}\n\n`).join(''));
}

function textStream(provider: ModelProvider, text: string) {
  const sse = (frame: object) => new Response('data: ' + JSON.stringify(frame) + '\n\n');
  switch (provider) {
    case 'anthropic':
      return sse({ type: 'content_block_delta', index: 0, delta: { type: 'text_delta', text } });
    case 'gemini':
      return sse({ candidates: [{ content: { parts: [{ text }] }, finishReason: 'STOP' }] });
    case 'ollama':
      return new Response(JSON.stringify({ message: { role: 'assistant', content: text }, done: true }));
    default:
      return chatStream({ content: text });
  }
}

async function runTool(name: string, provider: ModelProvider = 'openai') {
  const path = `native-${crypto.randomUUID()}.txt`;
  const file = join(getWorkspaceRoot(), path);
  writeFileSync(file, 'native-file-content');
  const backend = new OpenAICompatibleBackend('test', 'Test', 'https://chat.invalid', '', 'demo', provider);
  const backendSpy = spyOn(modelRouter, 'getBackend').mockReturnValue(backend);
  const capabilitySpy = spyOn(modelRouter, 'getCapability').mockReturnValue({
    ...DEFAULT_CAPABILITY, provider, supportToolCalling: true,
  });
  // 分类只授权读取文件。工具名和参数首段一起返回，后续分片只携带索引和剩余参数。
  const route = { intent: 'execution', complexity: 'simple', tool: 'file_read' };
  const toolStream = provider === 'openai'
    ? chatStream(
        { content: '读取中。' },
        { tool_calls: [{ index: 0, id: 'call_test', type: 'function', function: { name, arguments: '{"path":"' } }] },
        { tool_calls: [{ index: 0, function: { arguments: `${path}"}` } }] },
      )
    : new Response(providerStream(provider, DEFAULT_REQUEST_STYLES[provider], { path }));
  const fetch = spyOn(globalThis, 'fetch')
    .mockRejectedValue(new Error('意外的额外请求'))
    .mockResolvedValueOnce(textStream(provider, JSON.stringify(route)))
    .mockResolvedValueOnce(toolStream)
    .mockResolvedValueOnce(textStream(provider, '读取完成。'));
  const events = new EventBus();
  const seen: ZoraEvent[] = [];
  events.subscribe((event) => { seen.push(event); });
  const runner = new AgentRunner({ events });
  try {
    const state = runner.createRun({
      modelId: backend.id, privacyMode: 'allow_cloud', input: [{ type: 'text', text: `请读取 ${path}` }],
    });
    await runner.startRun(state.id);
    const requests = fetch.mock.calls.map(([, init]) => JSON.parse(String(init?.body)));
    return { path, state, seen, requests };
  } finally {
    fetch.mockRestore();
    capabilitySpy.mockRestore();
    backendSpy.mockRestore();
    unlinkSync(file);
  }
}

test('原生工具调用合并参数后只执行一次，助手正文不包含协议数据', async () => {
  const { path, state, seen, requests } = await runTool('file_read');
  expect(state.status).toBe('completed');
  expect(state.counters.toolCalls).toBe(1);
  expect(requests).toHaveLength(3);
  expect(requests[0].tools).toBeUndefined();
  expect(requests[1].tools).toMatchObject([{ function: { name: 'file_read' } }]);
  expect(requests[2].messages.slice(-2)).toEqual([
    {
      role: 'assistant', content: '读取中。',
      tool_calls: [{ type: 'function', id: 'call_test', function: { name: 'file_read', arguments: JSON.stringify({ path }) } }],
    },
    { role: 'tool', tool_call_id: 'call_test', content: expect.stringContaining('native-file-content') },
  ]);
  expect(JSON.stringify(seen)).not.toContain('call_test');
  expect(JSON.stringify(requests[2])).not.toContain('[tool_result ');
  expect(seen.filter((event) => event.type === 'tool.requested')).toMatchObject([
    { payload: { tool_name: 'file_read', preview: { path } } },
  ]);
  const deltas = seen.filter((event) => event.type === 'message.delta' && event.payload.role === 'assistant');
  expect(deltas.map((event) => event.payload.delta).join('')).toBe('读取中。读取完成。');
});

test('原生调用不能越过分类时授权的工具范围', async () => {
  const { state, seen } = await runTool('memory_search');
  expect(state.status).toBe('failed');
  expect(state.counters.toolCalls).toBe(0);
  expect(seen.some((event) => event.type.startsWith('tool.'))).toBe(false);
});

for (const provider of ['anthropic', 'gemini', 'ollama', 'deepseek', 'moonshot'] as const) {
  test(`${provider} 从声明工具到执行再回传结果，保留原生消息和关联信息`, async () => {
    const { path, state, seen, requests } = await runTool('file_read', provider);
    expect(state.status).toBe('completed');
    expect(state.counters.toolCalls).toBe(1);
    expect(requests).toHaveLength(3);
    const last = requests[2];
    const pair = (last.contents ?? last.messages).slice(-2);
    const name = 'file_read';
    const content = expect.stringContaining('native-file-content');
    const id = `call_${provider}`;
    const wire = JSON.stringify(last);
    expect(wire).not.toContain('Calling tool');
    expect(wire).not.toContain('[tool_result ');
    expect(wire).not.toContain('sourceModelId');
    if (provider === 'anthropic') {
      expect(pair).toEqual([
        { role: 'assistant', content: [{ type: 'tool_use', id, name, input: { path } }] },
        { role: 'user', content: [{ type: 'tool_result', tool_use_id: id, content }] },
      ]);
    } else if (provider === 'gemini') {
      const localId = seen.find((event) => event.type === 'tool.requested')?.payload.tool_call_id;
      expect(localId).toBeTruthy();
      expect(pair).toEqual([
        { role: 'model', parts: [{ functionCall: { name, id: localId, args: { path } }, thoughtSignature: 'signature' }] },
        { role: 'user', parts: [{ functionResponse: { name, id: localId, response: { output: content } } }] },
      ]);
      expect(JSON.stringify(seen)).not.toContain('signature');
    } else if (provider === 'ollama') {
      expect(pair).toEqual([
        { role: 'assistant', content: '', tool_calls: [{ function: { name, arguments: { path } } }] },
        { role: 'tool', tool_name: name, content },
      ]);
    } else {
      expect(pair).toEqual([
        {
          role: 'assistant', content: null, reasoning_content: '查询文件',
          tool_calls: [{ type: 'function', id, function: { name, arguments: JSON.stringify({ path }) } }],
        },
        { role: 'tool', tool_call_id: id, content },
      ]);
    }
  });
}
