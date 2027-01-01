import type { ModelToolCall, ModelToolResult } from '../../../../types';
import { toolResultText } from '../../utils/schema';

export { functionTools as buildTools } from '../../utils/schema';

/** Ollama 的原生聊天接口按原始调用顺序回传对象参数。 */
export function buildToolCalls(calls: readonly ModelToolCall[], text: string) {
  return {
    role: 'assistant', content: text,
    tool_calls: calls.map((call) => ({ function: { name: call.name, arguments: call.arguments } })),
  };
}

/** Ollama 使用工具名称关联执行结果。 */
export function buildToolResult(result: ModelToolResult) {
  return { role: 'tool', tool_name: result.name, content: toolResultText(result) };
}
