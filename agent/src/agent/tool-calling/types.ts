import type { ModelToolDefinition } from '../../models/types';
import type { Tool } from '../../tools/types';
import type { ToolCallRequest } from '../run/state';

/** 同一条助手消息发起的工具调用批次。 */
export interface ToolCallBatch {
  /** 发起调用的助手消息 ID，作为本批次标识。 */
  assistantMessageId: string;
  /** 按模型声明顺序排列，完成或转入审批的调用从待执行队列中移除。 */
  calls: ToolCallRequest[];
}

/**
 * 本轮工具调用协议。
 * `prompt` 在提示词中描述工具，`native` 使用模型原生工具参数，`none` 表示无工具可用。
 */
export type ToolCallingProtocol =
  | 'prompt'
  | 'native'
  | 'none';

/** 当前模型请求选用的工具调用方式和可用工具。 */
export interface ToolCallingContext {
  /** 根据本轮可用工具和模型能力选定的调用协议。 */
  protocol: ToolCallingProtocol;
  /** 已按策略和技能范围筛选的工具。协议为 `none` 时为空。 */
  tools: readonly Tool[];
  /** 仅原生协议使用。预算估算与模型请求共用同一份声明，不包含执行函数。 */
  definitions?: readonly ModelToolDefinition[];
}
