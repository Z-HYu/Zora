import { expect, spyOn, test } from 'bun:test';
import { contextBuilder } from '../src/agent/context/context-builder';
import { RunStore } from '../src/agent/run/store';
import { applyToolsToRequestBody } from '../src/models/adapters/tool-callings';
import { DEFAULT_CAPABILITY } from '../src/models/capability';
import { OpenAICompatibleBackend } from '../src/models/openai';
import { buildInferencePolicy } from '../src/models/policy';

const inputSchema = {
  type: 'object',
  properties: { path: { type: 'string' } },
  required: ['path'],
  additionalProperties: false,
};
const tool = { name: 'file_read', description: 'Read a file', inputSchema };
const fn = { name: 'file_read', description: tool.description };

test('empty and omitted tools leave the request unchanged', () => {
  const body = { messages: [] };
  for (const tools of [undefined, []]) {
    applyToolsToRequestBody({ body, style: 'openai_chat', tools });
    expect(body).toEqual({ messages: [] });
  }
});

test('duplicate or invalid tool names fail before changing the request', () => {
  for (const name of ['file_read', 'file.read', 'invalid name', 'a'.repeat(65)]) {
    const untouched = {};
    expect(() => applyToolsToRequestBody({
      body: untouched, style: 'openai_chat', tools: [tool, { ...tool, name }],
    })).toThrow('Invalid or duplicate tool name');
    expect(untouched).toEqual({});
  }
});

const functions = [{ type: 'function', function: { ...fn, parameters: inputSchema } }];
for (const [provider, expected] of [
  ['openai', functions],
  ['ollama', functions],
  ['anthropic', [{ ...fn, input_schema: inputSchema }]],
  ['gemini', [{ functionDeclarations: [{ ...fn, parametersJsonSchema: inputSchema }] }]],
] as const) {
  test(`${provider} serializes native tools after building the provider payload`, async () => {
    const backend = new OpenAICompatibleBackend('demo', 'demo', 'https://example.invalid', '', 'demo', provider);
    const fetch = spyOn(globalThis, 'fetch').mockResolvedValue(new Response(''));
    try {
      for await (const event of backend.generateStream({
        model: 'demo', messages: [{ role: 'user', content: 'Read README.md' }], tools: [tool],
      })) {
        expect(event.error).toBeUndefined();
      }
      const body = JSON.parse(String(fetch.mock.calls[0]?.[1]?.body));
      expect(body.tools).toEqual(expected);
    } finally {
      fetch.mockRestore();
    }
  });
}

test('native mode retains the allowed tool without injecting the text protocol', () => {
  const state = new RunStore().create({ input: [], modelId: 'mock-backend' });
  const policy = buildInferencePolicy(
    { intent: 'execution', complexity: 'simple', toolNames: ['file_read'] },
    { ...DEFAULT_CAPABILITY, supportToolCalling: true },
  );
  const context = contextBuilder.build(state, policy);
  expect(context.toolCalling.protocol).toBe('native');
  expect(context.toolCalling.tools.map((t) => t.name)).toEqual(['file_read']);
  expect(context.systemPrompt).not.toContain('<<<tool_call>>>');
  expect(context.systemPrompt).not.toContain('Available tools:');
});
