import type { ModelToolCall, ModelToolResult } from '../../../../types';
import { toolResultText } from '../../utils/schema';

export { functionTools as buildTools } from '../../utils/schema';

/** 一条助手消息共用推理内容，每个原生调用独立编码参数和签名。 */
export function buildToolCalls(calls: readonly ModelToolCall[], text: string) {
  const reasoning = calls[0]?.reasoningContent;
  return {
    role: 'assistant',
    content: text || null,
    ...(reasoning !== undefined && { reasoning_content: reasoning }),
    tool_calls: calls.map((call) => ({
      id: call.id,
      type: 'function',
      function: { name: call.name, arguments: JSON.stringify(call.arguments) },
      ...(call.thoughtSignature && { extra_content: { google: { thought_signature: call.thoughtSignature } } }),
    })),
  };
}

/** 使用模型给出的调用 ID 回传结果。 */
export function buildToolResult(result: ModelToolResult) {
  return { role: 'tool', tool_call_id: result.toolCallId, content: toolResultText(result) };
}
