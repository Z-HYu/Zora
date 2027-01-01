import type { ModelToolCall, ModelToolDefinition, ModelToolResult } from '../../../../types';

/** 使用 parametersJsonSchema 保留工具声明中的 JSON Schema 约束。 */
export function buildTools(tools: readonly ModelToolDefinition[]) {
  return [{
    functionDeclarations: tools.map(({ name, description, inputSchema }) => ({
      name, description, parametersJsonSchema: inputSchema,
    })),
  }];
}

/** 每个函数调用占用独立的 Part，签名只和原始函数调用一起回传。 */
export function buildToolCalls(calls: readonly ModelToolCall[], text: string) {
  return {
    role: 'model' as const,
    parts: [
      ...(text ? [{ text }] : []),
      ...calls.map((call) => ({
        functionCall: { ...(call.id && { id: call.id }), name: call.name, args: call.arguments },
        ...(call.thoughtSignature && { thoughtSignature: call.thoughtSignature }),
      })),
    ],
  };
}

/** 函数结果通过名称和调用标识与模型请求配对。 */
export function buildToolResult(result: ModelToolResult) {
  const response = result.status === 'completed'
    ? { output: result.content }
    : { error: result.content, status: result.status };
  return {
    role: 'user' as const,
    parts: [{ functionResponse: { id: result.toolCallId, name: result.name, response } }],
  };
}
