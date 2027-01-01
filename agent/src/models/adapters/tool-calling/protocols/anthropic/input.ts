import type { ModelToolCall, ModelToolDefinition, ModelToolResult } from '../../../../types';

/** 将工具参数声明写入 Messages API 的 input_schema。 */
export function buildTools(tools: readonly ModelToolDefinition[]) {
  return tools.map(({ name, description, inputSchema }) => ({ name, description, input_schema: inputSchema }));
}

/** 按顺序回传原始思考块、可见正文和全部工具调用，保留每项的调用标识。 */
export function buildToolCalls(calls: readonly ModelToolCall[], text: string) {
  return {
    role: 'assistant' as const,
    content: [
      ...(calls[0]?.thinkingBlocks ?? []),
      ...(text ? [{ type: 'text', text }] : []),
      ...calls.map((call) => ({ type: 'tool_use', id: call.id, name: call.name, input: call.arguments })),
    ],
  };
}

/** 工具结果是紧邻发起调用的助手消息的用户内容块。 */
export function buildToolResult(result: ModelToolResult) {
  return {
    role: 'user' as const,
    content: [{
      type: 'tool_result', tool_use_id: result.toolCallId, content: result.content,
      ...(result.status !== 'completed' && { is_error: true }),
    }],
  };
}
