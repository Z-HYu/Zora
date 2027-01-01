import { expect, spyOn, test } from 'bun:test';
import { collectModelResult } from '../../src/agent/inference/output-parser';
import type { ModelProvider } from '../../src/models/capability';
import { OpenAICompatibleBackend } from '../../src/models/openai';
import type { ModelStreamEvent } from '../../src/models/types';

const name = 'file_read';
const args = { path: '目录/说明.md' };
const tools = [{ name, description: '读取文件', inputSchema: { type: 'object' } }];
const open = { index: 0, id: 'call_1', type: 'function', function: { name, arguments: '' } };
const delta = (value: string) => ({ index: 0, function: { arguments: value } });
const calls = (...items: unknown[]) => ({ choices: [{ delta: { tool_calls: items } }] });
const anthropicStart = {
  type: 'content_block_start', index: 2, content_block: { type: 'tool_use', id: 'call_1', name, input: {} },
};
const anthropicDelta = (partial_json: string) => ({
  type: 'content_block_delta', index: 2, delta: { type: 'input_json_delta', partial_json },
});

async function read(provider: ModelProvider, frames: unknown[], enabled = true) {
  // 在任意字节处分块，覆盖中文、多字节字符、CRLF 和没有末尾换行的最后一帧。
  const wire = frames.map((frame) => {
    const data = typeof frame === 'string' ? frame : JSON.stringify(frame);
    return provider === 'ollama' ? data : 'data:' + data;
  }).join('\r\n\r\n');
  const body = new ReadableStream<Uint8Array>({
    start(controller) {
      for (const byte of new TextEncoder().encode(wire)) controller.enqueue(Uint8Array.of(byte));
      controller.close();
    },
  });
  const fetch = spyOn(globalThis, 'fetch').mockResolvedValue(new Response(body));
  try {
    const backend = new OpenAICompatibleBackend('test', 'test', 'https://example.invalid', '', 'test', provider);
    const events: ModelStreamEvent[] = [];
    for await (const event of backend.generateStream({ model: 'test', messages: [], tools: enabled ? tools : undefined })) {
      events.push(event);
    }
    return events;
  } finally {
    fetch.mockRestore();
  }
}

test('OpenAI 合并参数分片，正文与推理分别输出，工具 JSON 不进入正文', async () => {
  const events = await read('openai', [
    { choices: [{ delta: { reasoning_content: '分析', content: '稍等' } }] },
    calls(open), calls(delta('{"path":"目录/')), calls(delta('说明.md"}')),
    { choices: [{ delta: {}, finish_reason: 'tool_calls' }] },
    { choices: [], usage: {} }, '[DONE]',
  ]);
  expect(events.flatMap((e) => e.toolCalls ?? [])).toEqual([{ id: 'call_1', name, arguments: args }]);
  expect(events.map((e) => e.text).join('')).toBe('稍等');
  expect(events.map((e) => e.reasoning).join('')).toBe('分析');
  expect(events.filter((e) => e.done)).toHaveLength(1);
  const result = await collectModelResult((async function* () { yield* events; })(), { runId: 'r' });
  expect(result).toMatchObject({ type: 'tool_call', text: '稍等', toolCalls: [{ toolName: name, input: args, runId: 'r' }] });
});

test('兼容端点可分片返回函数名，末尾的完成标记无需换行', async () => {
  const events = await read('openai', [
    calls({ ...open, function: { name: 'file_' } }),
    calls({ index: 0, function: { name: 'read', arguments: JSON.stringify(args) } }),
    '[DONE]',
  ]);
  expect(events.flatMap((e) => e.toolCalls ?? [])).toEqual([{ id: 'call_1', name, arguments: args }]);
});

test('Anthropic 按块索引收集 tool_use，忽略其他内容块的结束事件', async () => {
  const events = await read('anthropic', [
    { type: 'content_block_stop', index: 1 }, anthropicStart,
    anthropicDelta('{"path":'), anthropicDelta('"目录/说明.md"}'),
    { type: 'content_block_stop', index: 2 }, { type: 'message_stop' },
  ]);
  expect(events.flatMap((e) => e.toolCalls ?? [])).toEqual([{ id: 'call_1', name, arguments: args }]);
});

test('Gemini 只使用首个候选的非思考 functionCall，保留同帧正文', async () => {
  const part = { functionCall: { name, args } };
  const events = await read('gemini', [{ candidates: [
    { content: { parts: [{ ...part, thought: true }, { text: '读取' }, part] }, finishReason: 'STOP' },
    { content: { parts: [part] } },
  ] }]);
  expect(events.map((e) => e.text).join('')).toBe('读取');
  expect(events.flatMap((e) => e.toolCalls ?? [])).toEqual([{ name, arguments: args }]);
});

test('Ollama 读取 NDJSON 的对象参数和没有换行的结束帧', async () => {
  const events = await read('ollama', [
    { message: { tool_calls: [{ function: { name, arguments: args } }] }, done: false },
    { done: true },
  ]);
  expect(events.flatMap((e) => e.toolCalls ?? [])).toEqual([{ name, arguments: args }]);
});

test('不同协议均在全部参数齐备后只发出一次调用数组，保留同名调用的声明顺序', async () => {
  const second = { path: '目录/其他.md' };
  const inputs = [args, second];
  const expected = inputs.map((input, i) => ({ id: 'call_' + (i + 1), name, arguments: input }));
  const streams: [ModelProvider, unknown[]][] = [
    ['openai', [
      calls(open, { ...open, index: 1, id: 'call_2' }),
      calls({ ...delta(JSON.stringify(second)), index: 1 }),
      calls(delta(JSON.stringify(args))),
      { choices: [{ finish_reason: 'tool_calls' }] }, '[DONE]',
    ]],
    ['anthropic', [
      anthropicStart, anthropicDelta(JSON.stringify(args)), { type: 'content_block_stop', index: 2 },
      { ...anthropicStart, index: 3, content_block: { ...anthropicStart.content_block, id: 'call_2' } },
      { ...anthropicDelta(JSON.stringify(second)), index: 3 },
      { type: 'content_block_stop', index: 3 }, { type: 'message_stop' },
    ]],
    ['gemini', [{ candidates: [{
      content: { parts: expected.map(({ id, arguments: args }) => ({ functionCall: { id, name, args } })) },
      finishReason: 'STOP',
    }] }]],
    ['ollama', [
      { message: { tool_calls: expected.map(({ id, arguments: args }) => ({ id, function: { name, arguments: args } })) } },
      { done: true },
    ]],
  ];
  for (const [provider, frames] of streams) {
    const events = await read(provider, frames);
    expect(events).toEqual([{ toolCalls: expected, done: false }, { done: true }]);
    const result = await collectModelResult((async function* () { yield* events; })(), { runId: 'r', protocol: 'native' });
    expect(result).toMatchObject({
      type: 'tool_call', text: '',
      toolCalls: expected.map((nativeCall) => ({ toolName: name, input: nativeCall.arguments, nativeCall })),
    });
    if (result.type === 'tool_call') expect(new Set(result.toolCalls.map((call) => call.id)).size).toBe(2);
  }
});

test('拒绝截断、格式错误、重复 ID 及未授权的输出，不把半成品交给工具执行层', async () => {
  const complete = { ...open, function: { name, arguments: '{}' } };
  for (const frames of [
    [calls(open), '[DONE]'],
    [calls(open), calls(delta('{}'))],
    [calls(open), '{', calls(delta('{}')), '[DONE]'],
    [calls(open), calls(delta('{"path":')), '[DONE]'],
    [calls(open), calls(delta('[]')), '[DONE]'],
    [calls(open), calls(delta('{}')), { choices: [{ finish_reason: 'length' }] }, '[DONE]'],
    [calls(open), calls(delta('{}')), { error: { message: 'failed' } }],
    [calls(complete, { ...complete, index: 1 }), '[DONE]'],
    [calls(complete, { ...open, index: 1, id: 'other' }), '[DONE]'],
    [calls(complete, { ...complete, index: 1, id: 'other', function: { name: 'file_write', arguments: '{}' } }), '[DONE]'],
    [calls(open), calls({ ...delta('{}'), index: 1 }), '[DONE]'],
    [calls({ ...open, function: { name: 'other', arguments: '{}' } }), '[DONE]'],
  ]) {
    const events = await read('openai', frames);
    expect(events.some((e) => e.toolCalls)).toBe(false);
    expect(events.at(-1)?.error).toBeTruthy();
  }
  const disabled = await read('openai', [calls(open), calls(delta('{}')), '[DONE]'], false);
  expect(disabled.at(-1)?.error).toBeTruthy();
  const truncated = await read('anthropic', [anthropicStart, anthropicDelta('{}')]);
  expect(truncated.at(-1)?.error).toBeTruthy();
});

test('工具块结束后连接中断，未收到消息完成信号时不执行', async () => {
  const anthropic = await read('anthropic', [
    anthropicStart, anthropicDelta('{}'), { type: 'content_block_stop', index: 2 },
  ]);
  const gemini = await read('gemini', [
    { candidates: [{ content: { parts: [{ functionCall: { name, args } }] } }] },
  ]);
  const ollama = await read('ollama', [
    { message: { tool_calls: [{ function: { name, arguments: args } }] }, done: false },
  ]);
  for (const events of [anthropic, gemini, ollama]) {
    expect(events.some((e) => e.toolCalls)).toBe(false);
    expect(events.at(-1)?.error).toBeTruthy();
  }
});
