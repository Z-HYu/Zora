import type { RequestStyle } from '../../../src/models/adapters/request-style';
import type { ModelProvider } from '../../../src/models/capability';

export const args = { path: '目录/样例.txt' };
export const tool = {
  name: 'file_read',
  description: '读取指定文件',
  inputSchema: { type: 'object', properties: { path: { type: 'string' } }, required: ['path'] },
};

function sse(...frames: object[]): string {
  return frames.map((frame) => `data: ${JSON.stringify(frame)}\n\n`).join('');
}

/** 用相同的工具输入模拟不同端点的响应，覆盖参数增量、完整对象、思考字段以及签名。 */
export function providerStream(provider: ModelProvider, style: RequestStyle, input = args): string {
  const name = tool.name;
  const id = `call_${provider}`;
  const json = JSON.stringify(input);
  switch (style) {
    case 'openai_chat': {
      const first = {
        index: 0, id, type: 'function', function: { name, arguments: '' },
        ...(provider === 'gemini' ? { extra_content: { google: { thought_signature: 'signature' } } } : {}),
      };
      const frame = (delta: object) => ({ choices: [{ index: 0, delta }] });
      const fragment = (value: string) => frame({ tool_calls: [{ index: 0, function: { arguments: value } }] });
      const reasoning = ['deepseek', 'moonshot', 'qwen'].includes(provider)
        ? { reasoning_content: '查询文件' }
        : {};
      return sse(
        frame({ role: 'assistant', ...reasoning }),
        frame({ tool_calls: [first] }),
        fragment(json.slice(0, 9)),
        fragment(json.slice(9)),
        { choices: [{ index: 0, delta: {}, finish_reason: 'tool_calls' }] },
        { choices: [], usage: { completion_tokens: 20 } },
      ) + 'data: [DONE]\n\n';
    }
    case 'anthropic_messages':
      return sse(
        { type: 'content_block_start', index: 0, content_block: { type: 'tool_use', id, name, input: {} } },
        { type: 'content_block_delta', index: 0, delta: { type: 'input_json_delta', partial_json: json } },
        { type: 'content_block_stop', index: 0 },
        { type: 'message_delta', delta: { stop_reason: 'tool_use' } },
        { type: 'message_stop' },
      );
    case 'gemini_native': {
      const part = { functionCall: { name, args: input }, thoughtSignature: 'signature' };
      return sse({ candidates: [{ content: { role: 'model', parts: [part] }, finishReason: 'STOP' }] });
    }
    case 'ollama_native':
      return [
        { message: { role: 'assistant', tool_calls: [{ function: { name, arguments: input } }] }, done: false },
        { message: { role: 'assistant', content: '' }, done: true, done_reason: 'stop' },
      ].map((frame) => JSON.stringify(frame)).join('\n');
  }
}
