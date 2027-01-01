import type { ModelProvider } from '../../capability';
import type { ModelToolCall, ModelToolDefinition, ModelToolResult } from '../../types';

/** 单次推理独享的解析状态，不能在请求之间复用。 */
export interface ToolCallParser {
  /** 按到达顺序收集一帧数据，不触发工具执行。 */
  accept(chunk: Record<string, unknown>): void;
  /** 流结束后校验参数和可用范围。receivedDone 表示收到了 SSE 的 [DONE] 标记。 */
  finish(receivedDone?: boolean): ModelToolCall[];
}

/** 同一种传输协议的工具声明、历史消息编码和响应解码。 */
export interface ToolCallingAdapter {
  /** 将本轮已授权的工具转换成厂商请求定义。 */
  buildTools(tools: readonly ModelToolDefinition[]): unknown[];
  /** 连同调用前已展示的正文，将本批全部调用还原为一条模型消息。 */
  buildToolCalls(calls: readonly ModelToolCall[], text: string): unknown;
  /** 编码执行结果，和发起调用的消息保持配对。 */
  buildToolResult(result: ModelToolResult): unknown;
  /** 仅允许解析本次已发送给模型的工具。 */
  createParser(tools: readonly ModelToolDefinition[], provider?: ModelProvider): ToolCallParser;
}
