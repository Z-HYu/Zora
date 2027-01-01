import type { ModelToolDefinition, ModelToolResult } from '../../../types';

/** OpenAI 兼容端点和 Ollama 共用函数声明结构，保留原始 JSON Schema。 */
export function functionTools(tools: readonly ModelToolDefinition[]) {
  return tools.map(({ name, description, inputSchema }) => ({
    type: 'function',
    function: { name, description, parameters: inputSchema },
  }));
}

/** 仅支持字符串结果的协议通过正文区分失败和拒绝。 */
export function toolResultText(result: ModelToolResult): string {
  return result.status === 'completed'
    ? result.content
    : JSON.stringify({ status: result.status, error: result.content });
}
