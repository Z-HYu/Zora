import { expect, spyOn, test } from 'bun:test';
import { DEFAULT_REQUEST_STYLES, resolveRequestStyle, type RequestStyle } from '../../src/models/adapters/request-style';
import { capabilityPresetFor, type ModelProvider } from '../../src/models/capability';
import { OpenAICompatibleBackend } from '../../src/models/openai';
import { buildInferencePolicy } from '../../src/models/policy';
import type { ModelStreamEvent, ModelToolResult } from '../../src/models/types';
import {
  buildAnthropicMessagesUrl, buildGeminiNativeStreamUrl, buildOllamaNativeChatUrl, buildOpenAIChatUrl,
} from '../../src/models/utils/request-url';
import { args, providerStream, tool } from './fixtures/provider-streams';

const endpoints: [label: string, provider: ModelProvider, endpoint: string, style: RequestStyle, append?: string][] = [
  // 对话模型设置中的十个预设和自定义端点。
  ['OpenAI', 'openai', 'https://api.openai.com/v1', 'openai_chat'],
  ['DeepSeek', 'deepseek', 'https://api.deepseek.com/v1', 'openai_chat'],
  ['Gemini', 'gemini', 'https://generativelanguage.googleapis.com/v1beta/openai', 'openai_chat'],
  ['Anthropic', 'anthropic', 'https://api.anthropic.com', 'anthropic_messages'],
  ['Zhipu GLM', 'zhipu', 'https://open.bigmodel.cn/api/paas/v4', 'openai_chat'],
  ['Qwen', 'qwen', 'https://dashscope.aliyuncs.com/compatible-mode/v1', 'openai_chat'],
  ['Kimi', 'moonshot', 'https://api.moonshot.cn/v1', 'openai_chat'],
  ['MiniMax', 'minimax', 'https://api.minimax.chat/v1', 'openai_chat'],
  ['Ollama', 'ollama', 'http://localhost:11434/v1', 'openai_chat'],
  ['LM Studio', 'openai_compatible', 'http://localhost:1234/v1', 'openai_chat'],
  ['Custom', 'custom', 'https://gateway.invalid/v1', 'openai_chat'],
  // 预设之外的兼容网关及原生地址。
  ['Gemini 原生', 'gemini', 'https://generativelanguage.googleapis.com/v1beta', 'gemini_native'],
  ['Ollama 原生', 'ollama', 'http://localhost:11434', 'ollama_native'],
  ['MiniMax 兼容', 'minimax', 'https://api.minimaxi.com/anthropic', 'anthropic_messages'],
  ['DeepSeek 兼容', 'deepseek', 'https://api.deepseek.com/anthropic', 'anthropic_messages'],
  ['自定义对话接口', 'custom', 'https://gateway.invalid/v1/chat/completions', 'openai_chat', ''],
  ['自定义消息接口', 'custom', 'https://gateway.invalid/v1/messages', 'anthropic_messages', ''],
  ['自定义生成接口', 'custom', 'https://gateway.invalid/v1beta/models/demo:streamGenerateContent', 'gemini_native', '?alt=sse'],
  ['自定义本地接口', 'custom', 'https://gateway.invalid/api/chat', 'ollama_native', ''],
  ['SiliconFlow', 'siliconflow', 'https://api.siliconflow.cn/v1', 'openai_chat'],
  ['Volcengine', 'volcengine', 'https://ark.cn-beijing.volces.com/api/v3', 'openai_chat'],
  ['xAI', 'xai', 'https://api.x.ai/v1', 'openai_chat'],
  ['Together AI', 'together', 'https://api.together.xyz/v1', 'openai_chat'],
];

test('端点样例覆盖除本地 mock 外的全部厂商', () => {
  const covered = new Set<string>(endpoints.map(([, provider]) => provider));
  expect([...covered].sort()).toEqual(Object.keys(DEFAULT_REQUEST_STYLES).filter((key) => key !== 'mock').sort());
});

test('按实际端点区分协议，忽略尾斜杠、查询串和主机名中的近似匹配', () => {
  expect(resolveRequestStyle('https://gateway.invalid/v1/chat/completions/', 'gemini')).toBe('openai_chat');
  expect(resolveRequestStyle('https://gateway.invalid/anthropic/v1/', 'custom')).toBe('anthropic_messages');
  expect(resolveRequestStyle('https://anthropic.com.example.net/v1', 'custom')).toBe('openai_chat');
  expect(resolveRequestStyle('https://gateway.invalid/v1?redirect=/messages', 'custom')).toBe('openai_chat');
  expect(resolveRequestStyle('https://generativelanguage.googleapis.com/v1beta', 'custom')).toBe('gemini_native');
  expect(resolveRequestStyle('http://localhost:11434/v1/', 'custom')).toBe('openai_chat');
  expect(resolveRequestStyle('http://localhost:11434/api/', 'custom')).toBe('ollama_native');
});

const { name, description, inputSchema } = tool;
test('自定义接口补全请求路径时保留查询参数，已给出的完整路径只使用一次', () => {
  const base = 'https://gateway.invalid';
  const full = base + '/v1/chat/completions?api-version=1';
  expect(buildOpenAIChatUrl(full)).toBe(full);
  expect(buildAnthropicMessagesUrl(base + '/v1/?x=1')).toBe(base + '/v1/messages?x=1');
  expect(buildOllamaNativeChatUrl(base + '/api?x=1')).toBe(base + '/api/chat?x=1');
  const model = base + '/v1beta/models/demo';
  expect(buildGeminiNativeStreamUrl(model + ':generateContent?x=1&alt=json', 'unused'))
    .toBe(model + ':streamGenerateContent?x=1&alt=sse');
});

const functions = [{ type: 'function', function: { name, description, parameters: inputSchema } }];
const definitions = {
  openai_chat: functions,
  anthropic_messages: [{ name, description, input_schema: inputSchema }],
  gemini_native: [{ functionDeclarations: [{ name, description, parametersJsonSchema: inputSchema }] }],
  ollama_native: functions,
};
const suffix = {
  openai_chat: '/chat/completions',
  anthropic_messages: '/v1/messages',
  gemini_native: '/models/demo:streamGenerateContent?alt=sse',
  ollama_native: '/api/chat',
};

test('原生历史在同一助手消息内声明多项调用，随后的成功结果与拒绝结果按协议组装', async () => {
  const toolCalls = [
    { id: 'a', name, arguments: args },
    { id: 'b', name, arguments: { path: '另一个文件.txt' } },
  ];
  const results: ModelToolResult[] = [
    { role: 'tool', name, toolCallId: 'a', status: 'completed', content: '已读取' },
    { role: 'tool', name, toolCallId: 'b', status: 'denied', content: '已拒绝' },
  ];
  const denied = JSON.stringify({ status: 'denied', error: '已拒绝' });
  const text = '开始读取。';
  const expected = {
    openai: [
      {
        role: 'assistant', content: text,
        tool_calls: toolCalls.map((call) => ({
          id: call.id, type: 'function', function: { name, arguments: JSON.stringify(call.arguments) },
        })),
      },
      { role: 'tool', tool_call_id: 'a', content: '已读取' },
      { role: 'tool', tool_call_id: 'b', content: denied },
    ],
    anthropic: [
      {
        role: 'assistant',
        content: [
          { type: 'text', text },
          ...toolCalls.map((call) => ({ type: 'tool_use', id: call.id, name, input: call.arguments })),
        ],
      },
      {
        role: 'user',
        content: [
          { type: 'tool_result', tool_use_id: 'a', content: '已读取' },
          { type: 'tool_result', tool_use_id: 'b', content: '已拒绝', is_error: true },
        ],
      },
    ],
    gemini: [
      {
        role: 'model',
        parts: [{ text }, ...toolCalls.map((call) => ({ functionCall: { id: call.id, name, args: call.arguments } }))],
      },
      {
        role: 'user',
        parts: [
          { functionResponse: { id: 'a', name, response: { output: '已读取' } } },
          { functionResponse: { id: 'b', name, response: { error: '已拒绝', status: 'denied' } } },
        ],
      },
    ],
    ollama: [
      {
        role: 'assistant', content: text,
        tool_calls: toolCalls.map((call) => ({ function: { name, arguments: call.arguments } })),
      },
      { role: 'tool', tool_name: name, content: '已读取' },
      { role: 'tool', tool_name: name, content: denied },
    ],
  };
  for (const provider of ['openai', 'anthropic', 'gemini', 'ollama'] as const) {
    const backend = new OpenAICompatibleBackend('test', provider, 'https://example.invalid', '', 'demo', provider);
    const fetch = spyOn(globalThis, 'fetch').mockResolvedValue(new Response(''));
    try {
      for await (const event of backend.generateStream({
        model: 'demo', tools: [tool], messages: [{ role: 'assistant', content: text, toolCalls }, ...results],
      })) expect(event.error).toBeUndefined();
      const body = JSON.parse(String(fetch.mock.calls[0]![1]?.body));
      expect(body.messages ?? body.contents).toEqual(expected[provider]);
    } finally {
      fetch.mockRestore();
    }
  }
});

for (const [label, provider, endpoint, style, append = suffix[style]] of endpoints) {
  test(`${label} 使用 ${style} 发送工具定义并还原一次调用`, async () => {
    expect(resolveRequestStyle(endpoint, provider, label)).toBe(style);
    const model = provider === 'anthropic' ? 'claude-sonnet-4-6' : provider === 'openai' ? 'gpt-4o' : 'demo';
    const backend = new OpenAICompatibleBackend('test', label, endpoint, 'test-key', model, provider);
    const policy = buildInferencePolicy(
      { intent: 'execution', complexity: 'complex', toolNames: [name] },
      { ...capabilityPresetFor(provider), supportToolCalling: true },
    );
    const fetch = spyOn(globalThis, 'fetch').mockResolvedValue(new Response(providerStream(provider, style)));
    try {
      const events: ModelStreamEvent[] = [];
      for await (const event of backend.generateStream({
        model, messages: [{ role: 'user', content: '读取样例文件' }], tools: [tool], policy,
      })) {
        expect(event.error).toBeUndefined();
        events.push(event);
      }
      expect(fetch).toHaveBeenCalledTimes(1);
      const [url, init] = fetch.mock.calls[0]!;
      expect(String(url)).toBe(endpoint + append);
      const body = JSON.parse(String(init?.body));
      expect(body.tools).toEqual(definitions[style]);
      if (provider === 'anthropic') {
        expect(body.thinking.budget_tokens).toBeGreaterThanOrEqual(1024);
        expect(body.thinking.budget_tokens).toBeLessThan(body.max_tokens);
        expect(body.temperature).toBeUndefined();
      }
      if (provider === 'openai') expect(body.reasoning_effort).toBeUndefined();
      if (style === 'gemini_native') {
        expect(body.contents).toEqual([{ role: 'user', parts: [{ text: '读取样例文件' }] }]);
      } else {
        expect(body.messages).toEqual([{ role: 'user', content: '读取样例文件' }]);
      }
      const calls = events.flatMap((event) => event.toolCalls ?? []);
      expect(calls).toMatchObject([{ name, arguments: args }]);
      if (style === 'openai_chat' || style === 'anthropic_messages') {
        expect(calls[0]?.id).toBe(`call_${provider}`);
      }
      if (style === 'gemini_native' || provider === 'gemini') {
        expect(calls[0]?.thoughtSignature).toBe('signature');
      }
      if (style === 'openai_chat' && (provider === 'deepseek' || provider === 'moonshot')) {
        expect(calls[0]?.reasoningContent).toBe('查询文件');
      }
      expect(events.map((event) => event.text).join('')).toBe('');
      expect(events.at(-1)?.done).toBe(true);
    } finally {
      fetch.mockRestore();
    }
  });
}
