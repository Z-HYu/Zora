import type { Locale } from '../../i18n/locale';
import type { ModelToolCall } from '../../models/types';
import type { ContentPart, PrivacyMode } from '../../events/protocol';
import type { CompactionSummary } from '../context/compactor';
import type { ToolCallBatch } from '../tool-calling/types';

/** 单轮执行的生命周期状态，完成、失败和取消均为终态。 */
export type RunStatus =
  | 'pending'
  | 'running'
  | 'waiting_for_approval'
  | 'waiting_for_user_input'
  | 'paused'
  | 'completed'
  | 'failed'
  | 'cancelled';

/** 策略引擎评估工具调用是否需要审批时使用的风险等级。 */
export type RiskLevel = 'low' | 'medium' | 'high';

/** 消息在对话历史中的来源角色，构造模型输入时可按后端要求转换。 */
export type AgentMessageRole = 'system' | 'user' | 'assistant' | 'tool';

/** 工具结果消息的终态，`denied` 包括策略拦截和用户拒绝。 */
export type ToolMessageStatus = 'completed' | 'failed' | 'denied';

/** 从用户输入中提取的附件引用，构建上下文时再按需读取图片。 */
export interface MessageAttachment {
  /** 图片可作为多模态输入，普通文件以文字说明呈现。 */
  kind: 'image' | 'file';
  /** 显示名称，未指定时从路径或 URI 提取，缺失时使用本地化名称。 */
  name: string;
  /** 执行设备上的本地文件路径。 */
  path?: string;
  /** 附件资源地址，图片可使用远程 URL 或数据 URI。 */
  uri?: string;
  /** 输入声明或根据文件扩展名推断的 MIME 类型。 */
  mime?: string;
  /** 客户端报告的文件大小，单位为字节。 */
  size?: number;
}

/** 助手声明的一项工具调用。执行结果通过本地 ID 关联，保留模型原始声明顺序。 */
export interface AssistantToolCall {
  /** 本地工具调用 UUID。 */
  id: string;
  /** 注册表中的工具名称。 */
  toolName: string;
  /** 仅供同一端点续写的调用和签名。 */
  nativeCall?: ModelToolCall;
}

/** 供上下文构建和历史恢复使用的消息，工具调用与结果通过本地调用 ID 关联。 */
export interface AgentMessage {
  /** 消息标识，同一条助手回复的所有增量共用此 ID。 */
  id: string;
  /** 已提交及生成中消息所属的执行 ID，临时拼接的提示片段可省略。 */
  runId?: string;
  /** 消息所属的会话 ID，用于关联不同轮次的历史。 */
  threadId?: string;
  /** 用户消息来自配对设备或浏览器，恢复执行时据此保留远程来源限制。 */
  remote?: boolean;
  /** 用户提交消息时的技能选择，供恢复执行时沿用。 */
  skillSelection?: import('../../skills/matcher').SkillSelection;
  /** 决定上下文如何呈现这条消息的来源角色。 */
  role: AgentMessageRole;
  /** 供模型上下文使用的文本，工具消息在此保存结果摘要。 */
  content: string;
  /** 标记被中断的助手回复。历史记录保留中断前已显示的原文，供后续轮次续写。 */
  status?: 'interrupted';
  /** 随用户消息提交的图片和文件，按输入顺序排列。 */
  attachments?: MessageAttachment[];
  /** 此消息用于直接生图，后续模型上下文会隐藏原始提示词和附件。 */
  directImage?: boolean;
  /** 助手按声明顺序发起的所有调用，旧版单项记录可能只有 toolCallId。 */
  toolCalls?: AssistantToolCall[];
  /** 单次调用的助手记录和每条工具结果使用的调用 ID。 */
  toolCallId?: string;
  /** 仅用于同一轮同一端点的原生工具回传，不写入公开消息事件。 */
  nativeCall?: ModelToolCall;
  /** 该调用在工具注册表中的名称。 */
  toolName?: string;
  /** 工具结果消息的最终状态，压缩历史时据此区分完成、失败和拒绝。 */
  toolStatus?: ToolMessageStatus;
  /** 消息创建时间，单位为 Unix 毫秒。 */
  createdAt: number;
}

/** 观察记录的分类，区分工具失败、策略拦截和用户主动拒绝。 */
export type ObservationKind =
  | 'tool_result'
  | 'tool_denied'
  | 'tool_failed'
  | 'user_denied'
  | 'budget'
  | 'error';

/** 本轮执行产生的观察记录，可为消息历史及滚动摘要尚未覆盖的结果提供补充。 */
export interface Observation {
  /** 观察记录自身的 ID，独立于消息和工具调用。 */
  id: string;
  /** 产生这条记录的事件类别。 */
  kind: ObservationKind;
  /** 关联的调用 ID，用于避免在模型上下文中重复呈现相同结果。 */
  toolCallId?: string;
  /** 产生结果的工具名，供生成本轮记忆摘要时汇总。 */
  toolName?: string;
  /** 可直接放入模型上下文的简短说明。 */
  summary: string;
  /** 结构化结果或错误详情，过大的输出可仅保留外部文件引用。 */
  data?: unknown;
  /** 记录生成时间，单位为 Unix 毫秒。 */
  createdAt: number;
}

/** 单轮执行预算，执行器在进入下一步前检查剩余额度。 */
export interface RunBudgets {
  /** 模型循环和本地任务可执行的最大步数。 */
  maxSteps: number;
  /** 工具请求次数上限，等待审批或遭拒的请求也计入。 */
  maxToolCalls: number;
  /** 执行时间上限，单位为毫秒，恢复时扣除暂停或等待审批的时间。 */
  maxRuntimeMs: number;
  /** 路由分类、语义压缩和助手推理共用的模型调用次数上限。 */
  maxModelCalls: number;
  /** 单次工具调用的默认超时时间，单位为毫秒，工具自身的设置优先。 */
  toolTimeoutMs: number;
}

/** 本轮在内存中累计的预算用量。冷恢复时按数据库记录还原工具次数，其他计数重新初始化。 */
export interface RunCounters {
  /** 已开始的执行步数，进入步骤时即计数。 */
  steps: number;
  /** 已提交给策略检查的工具请求数，审批通过后执行同一请求不重复计数。 */
  toolCalls: number;
  /** 已发起的模型调用次数，包括路由分类和可选的语义压缩。 */
  modelCalls: number;
  /** 计算已用时长的起点，单位为 Unix 毫秒，恢复时按等待时长顺延。 */
  startedAt: number;
}

/** 模型或本地处理器发起的工具请求，执行前仍需通过策略和权限检查。 */
export interface ToolCallRequest {
  /** 贯穿请求、审批、执行和结果记录的调用 UUID。 */
  id: string;
  /** 发起调用的执行 ID，决定结果归属。 */
  runId: string;
  /** 用于查找工具实现和权限规则的注册名。 */
  toolName: string;
  /** 待按工具参数约束校验的原始输入。 */
  input: unknown;
  /** 保留提供方的调用标识与回传信息，审批和执行仍使用本地 UUID。 */
  nativeCall?: ModelToolCall;
  /** 请求事件已提交，暂停后无需重新发布。 */
  requested?: boolean;
  /** 参数帧的发布进度。恢复时只补发尚未提交的帧。 */
  argumentsState?: 'sent' | 'completed';
  /** 请求所属的技能 ID，执行时须与当前激活的技能一致。 */
  skillId?: string;
  /** 参与风险评估的提示值，恢复请求时取自已保存的风险等级。 */
  riskHint?: RiskLevel;
  /** 发起请求的时间，单位为 Unix 毫秒。 */
  createdAt: number;
}

/** RunStore 管理的单轮可变执行状态，同一会话一次只允许一个活跃轮次。 */
export interface RunState {
  /** 创建时固定的语言，审批、暂停后继续和重启恢复时沿用。 */
  readonly locale: Locale;
  /** 本轮执行的 UUID，暂停和恢复沿用同一标识。 */
  id: string;
  /** 本轮所属会话的 UUID。 */
  threadId: string;
  /** SQLite 在创建时分配的会话内轮次序号，从 1 开始。 */
  readonly runSeq: number;
  /** 发起执行的用户标识，默认使用 `user_local`。 */
  userId: string;
  /** 承载本轮执行的设备标识。 */
  deviceId: string;
  /** 配对设备通过控制命令发起时为真，恢复时也沿用消息中的远程标记。 */
  remote: boolean;
  /** 请求是否来自浏览器连接，用于限制本地图片访问和自管理操作。 */
  browser?: boolean;
  /** 当前生命周期状态，决定能否暂停、恢复或处理审批。 */
  status: RunStatus;
  /** 创建本轮时提交的原始内容片段，保留输入顺序及附件信息。 */
  input: ContentPart[];
  /** 加载时尚未被摘要覆盖的会话历史，随后按顺序追加本轮消息。 */
  messages: AgentMessage[];
  /** 本轮产生的观察记录，从数据库恢复时初始为空。 */
  observations: Observation[];
  /** 技能选择方式，可关闭或指定技能，缺省时自动匹配。 */
  skillSelection?: import('../../skills/matcher').SkillSelection;
  /** 本轮锁定的技能包，激活结束时释放。 */
  skill?: import('../../skills/registry').Activation;
  /** 用户拒绝当前技能的工具调用后置为真，阻止本轮继续派发该技能的工具。 */
  skillDenied?: boolean;
  /** 当前激活的技能 ID，用于限定可调用的工具。 */
  activeSkillId?: string;
  /** 本次技能激活记录的 ID，用于关联工具调用和技能结束事件。 */
  skillActivationId?: string;
  /** 等待用户决定的审批 ID，处理决定或取消后清除。 */
  pendingApprovalId?: string;
  /** 与待决审批绑定的原始工具请求。 */
  pendingToolCall?: ToolCallRequest;
  /** 策略已放行或用户已批准的请求，若在执行前暂停，恢复时继续处理。 */
  approvedToolCall?: ToolCallRequest;
  /** 本轮尚未交给审批或执行完毕的调用，始终保持声明顺序。 */
  pendingBatch?: ToolCallBatch;
  /** 正在执行的本地调用 ID。所有执行结束前禁止暂停。 */
  executingToolCallIds?: Set<string>;
  /** 限制模型后端和工具访问范围的隐私模式，默认为 `local_only`。 */
  privacyMode: PrivacyMode;
  /** 本轮使用的模型 ID，可继承会话设置，未指定时跟随全局默认值。 */
  modelId?: string;
  /** 本轮事件共用的追踪 ID。 */
  traceId?: string;
  /** 本轮根事件 `run.started` 的 ID，供后续事件用作默认父事件。 */
  rootEventId?: string;
  /** 会话最新的滚动摘要，随会话持久化并标记已覆盖的历史边界。 */
  compactionSummary?: CompactionSummary;
  /** 本轮上下文窗口上限，单位为 token，缺省时使用模型配置。 */
  contextWindow?: number;
  /** 本轮是否允许模型生成语义摘要，优先于执行器设置和环境变量。 */
  enableLlmCompaction?: boolean;
  /** 合并默认配置与本轮覆盖项后的执行预算。 */
  budgets: RunBudgets;
  /** 与预算比较的累计用量和计时起点。 */
  counters: RunCounters;
  /** 执行失败时记录的原因。 */
  error?: string;
  /** 本轮创建时间，单位为 Unix 毫秒，暂停和恢复不会改变该值。 */
  createdAt: number;
  /** 最近一次状态更新时间，单位为 Unix 毫秒，也用于计算等待时长。 */
  updatedAt: number;
}

/** 模型输出的三种形态。流式解析器通过回调发送增量，结束时返回工具请求或最终回复。 */
export type AgentModelResult =
  | {
    /** 表示当前回复仍在生成。 */
    type: 'message_delta';
    /** 接收本段文本的助手消息 ID。 */
    messageId: string;
    /** 需要按到达顺序追加的可见文本。 */
    delta: string;
  }
  | {
    /** 表示模型请求调用工具，执行器须先检查权限。 */
    type: 'tool_call';
    /** 工具请求前已展示的回复文本，不含工具协议内容。 */
    text: string;
    /** 同一次模型回复的全部调用，已按模型声明顺序整理。 */
    toolCalls: ToolCallRequest[];
  }
  | {
    /** 表示模型已完成文本回复。 */
    type: 'final';
    /** 最终回复沿用的助手消息 ID。 */
    messageId: string;
    /** 完整回复文本，续写时包含暂停前已展示的前缀。 */
    text: string;
  };

/** 创建执行时使用的默认预算，从数据库恢复时也以此初始化。 */
export const DEFAULT_BUDGETS: RunBudgets = {
  maxSteps: 20,
  maxToolCalls: 10,
  maxRuntimeMs: 5 * 60 * 1000,
  maxModelCalls: 20,
  toolTimeoutMs: 30 * 1000,
};

/** 将用量清零，以传入的 Unix 毫秒时间或当前时间为计时起点。 */
export function createDefaultCounters(now = Date.now()): RunCounters {
  return {
    steps: 0,
    toolCalls: 0,
    modelCalls: 0,
    startedAt: now,
  };
}
