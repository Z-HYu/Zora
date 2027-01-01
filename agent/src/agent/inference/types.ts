import type { ToolCallingProtocol } from '../tool-calling/types';

/** 将模型输出流还原为助手回复或工具请求时使用的标识、续写上下文和回调。 */
export interface CollectOptions {
  /** 解析出的工具请求所属的运行 ID。 */
  runId: string;
  /** 本轮工具协议。原生模式将正文视为普通文本，省略时兼容提示词标记。 */
  protocol?: ToolCallingProtocol;
  /** 当前模型端点的本地 ID，限定原生调用信息可回传的范围。 */
  sourceModelId?: string;
  /** 原生调用发起时的模型配置指纹，供后续请求检查。 */
  sourceModelKey?: string;
  /** 文本增量和最终回复共用的消息 ID。续写时传入原消息 ID，省略时生成新 ID。 */
  messageId?: string;
  /** 当前激活的技能 ID，随解析出的工具请求传递。 */
  skillId?: string;
  /** 已显示的回复前缀，保留未闭合的 Markdown 代码围栏，续写时不重复推送。 */
  replyPrefix?: string;
  /** 提示中提供给模型的续写片段。仅移除输出开头的完整匹配，空串或省略时不去重。 */
  echoPrefix?: string;
  /** 按顺序接收新增的可见正文。解析器会等待回调完成再继续读取。 */
  onDelta?: (messageId: string, delta: string) => void | Promise<void>;
  /** 单独接收模型返回的推理摘要片段，回调完成后再处理同一分块中的正文。 */
  onReasoningDelta?: (delta: string) => void | Promise<void>;
}
