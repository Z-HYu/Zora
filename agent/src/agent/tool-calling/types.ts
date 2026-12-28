import type { Tool } from '../../tools/types';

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
}
