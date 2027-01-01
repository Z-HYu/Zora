import { expect, spyOn, test } from 'bun:test';
import { AgentRunner } from '../src/agent/runner';
import { EventBus } from '../src/events/bus';
import { withLocale } from '../src/i18n/locale';
import { mergeCapability } from '../src/models/capability';
import { modelProperties, validateParameters } from '../src/models/registry';
import { modelRouter } from '../src/models/router';

const chat = {
  name: 'test', provider: 'openai_compatible', purpose: 'chat',
  endpoint: 'https://example.invalid/v1', modelId: 'demo', apiKey: 'test-key',
};

test('仅对话模型可选工具调用协议，默认使用提示词', () => {
  const properties = withLocale('zh', () => modelProperties(chat));
  expect(properties['toolCalling']).toMatchObject({
    title: '工具调用协议', enum: ['prompt', 'native'], default: 'prompt',
  });
  expect(() => validateParameters(properties, { toolCalling: 'none' })).toThrow();
  for (const purpose of ['image_generation', 'embedding']) {
    expect(modelProperties({ ...chat, purpose })).not.toHaveProperty('toolCalling');
  }
  const deepseek = withLocale('en', () => modelProperties({
    ...chat, provider: 'deepseek', modelId: 'deepseek-v4-flash',
  }));
  expect(deepseek['toolCalling']?.title).toBe('Tool calling protocol');
  expect(deepseek).toHaveProperty('reasoningEffort');
});

test('合并模型能力时保留显式原生调用开关', () => {
  for (const supportToolCalling of [true, false]) {
    expect(mergeCapability({ supportToolCalling }).supportToolCalling).toBe(supportToolCalling);
  }
});

test('保存的协议控制推理请求，不向厂商透传配置字段，分类请求不附带工具', async () => {
  const requests: Record<string, unknown>[] = [];
  const previous = modelRouter.getActiveBackend().id;
  let probing = true;
  const fetch = spyOn(globalThis, 'fetch').mockImplementation((async (_url, init) => {
    const body = JSON.parse(String(init?.body));
    requests.push(body);
    const content = !probing && requests.length === 1
      ? JSON.stringify({ intent: 'execution', complexity: 'simple', tool: 'file_read' })
      : 'ok';
    return new Response('data: ' + JSON.stringify({ choices: [{ delta: { content } }] }) + '\n\ndata: [DONE]\n\n');
  }) as typeof globalThis.fetch);
  const runner = new AgentRunner({ events: new EventBus() });
  let id: string | undefined;
  try {
    const probe = await modelRouter.testEndpoint(chat);
    probing = false;
    const probeId = String(probe.payload['probe_id']);
    expect(probe.payload).toHaveProperty('capability.parameter_schema.properties.toolCalling');
    const added = modelRouter.addEndpoint({ ...chat, probeId });
    if (!added.ok) throw new Error(added.message);
    id = added.id;
    expect(modelRouter.getCapability(id).supportToolCalling).toBeFalsy();

    for (const toolCalling of ['native', 'prompt']) {
      const update = modelRouter.updateEndpoint({ ...chat, id, probeId, parameters: { toolCalling } });
      expect(update.ok).toBe(true);
      expect(modelRouter.getActiveCapability().supportToolCalling).toBe(toolCalling === 'native');
      expect(modelRouter.getBackendMetadataList().find((m) => m.id === id)?.parameters).toEqual({ toolCalling });
      requests.length = 0;
      const state = runner.createRun({
        modelId: id, privacyMode: 'allow_cloud', input: [{ type: 'text', text: '读取 README.md' }],
      });
      try {
        await runner.startRun(state.id);
        expect(state.status).toBe('completed');
        expect(requests).toHaveLength(2);
        expect(requests[0]).not.toHaveProperty('tools');
        for (const request of requests) expect(request).not.toHaveProperty('toolCalling');
        if (toolCalling === 'native') {
          expect(requests[1]?.['tools']).toMatchObject([{ function: { name: 'file_read' } }]);
          expect(JSON.stringify(requests[1]?.['messages'])).not.toContain('<<<tool_call>>>');
        } else {
          expect(requests[1]).not.toHaveProperty('tools');
          expect(JSON.stringify(requests[1]?.['messages'])).toContain('<<<tool_call>>>');
        }
      } finally {
        runner.deleteThread(state.threadId);
      }
    }
  } finally {
    fetch.mockRestore();
    if (id) {
      modelRouter.deleteEndpoint(id);
      modelRouter.activateEndpoint(previous);
    }
  }
});
