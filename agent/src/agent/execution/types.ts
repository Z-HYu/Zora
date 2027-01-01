/** 单个请求的准备结果。每个请求独立通过策略检查，等待审批时中断当前调度。 */
export type ToolPreparation =
  | 'ready'
  | 'finished'
  | 'suspended';

/** 准备工具调用所需的来源信息，模型批次已在助手消息提交时持久化。 */
export interface ToolRequestSource {
  /** 触发请求的消息 ID。模型使用助手消息，本地操作可能使用用户消息。 */
  messageId: string;
  /** 当前运行范围内是否允许向执行器提交该工具。 */
  advertised: boolean;
  /** 模型批次复用已有的队列记录，本地操作在请求时新建记录。 */
  queued: boolean;
}
