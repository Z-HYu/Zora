import type { ModelBackend, ModelMessage } from '../../models/types';
import type { Tool } from '../../tools/types';
import type { AgentMessage } from '../run/state';
import type { ToolCallingContext } from '../tool-calling/types';
import type { CompactionStrategy, CompactionSummary } from './compactor';

/** 图片可直接传给模型的地址，或无法附加图片时写入正文的原因。 */
export type ImageResolution = { url: string } | { reason: string };

/** 单次模型请求的上下文配置，不回写到运行状态。 */
export interface ContextBuildOptions {
  /** 提供模型标识和续写能力。省略时按运行状态解析模型标识，续写采用显式提示。 */
  backend?: ModelBackend;
  /** 请求是否发往云端。调用方需明确传入 `true` 才会按云端规则过滤敏感记忆。 */
  isCloudModel?: boolean;
  /** 输入和输出共用的 token 窗口，优先于运行配置，两者均未指定时为 32768。 */
  contextWindow?: number;
  /** 是否根据最近一条用户消息检索长期记忆，默认开启。 */
  enableMemoryRecall?: boolean;
  /** 未完成回复中已向用户展示的文本，仅供本次续写使用，不纳入滚动摘要。 */
  replyPrefix?: string;
}

/** 单次组装完成后的输入预算快照。消息的 token 开销由本地估算。 */
export interface ContextBudgetSnapshot {
  /** 模型的完整上下文窗口，包含为输出预留的 token。 */
  contextWindow: number;
  /** 估算最终消息和原生工具声明的 token 总数，不含输出预留量。 */
  estimatedTokens: number;
  /** 输入占完整窗口的比例，范围为 0 到 1，保留四位小数。 */
  utilization: number;
  /** 最终输入各部分占用的 token 数。 */
  breakdown: {
    /** 系统提示、原生工具声明和固定的技能参考消息，后者仍使用用户角色。 */
    system: number;
    /** 实际放入消息列表的滚动摘要，未放入时为 0。 */
    summary: number;
    /** 对话、工具记录、观察结果以及续写所需的文本和指令。 */
    conversation: number;
    /** 裁剪后保留的长期记忆块。 */
    memory: number;
  };
  /** 最终注入的记忆 ID，预算不足而移除记忆块时为空。 */
  injectedMemoryIds: string[];
  /** 与 `injectedMemoryIds` 按下标对应的记忆类别。 */
  injectedMemoryKinds: string[];
  /** 历史消息压缩阶段的统计，早于最终的输入预算检查。 */
  compaction: {
    /** 本轮是否缩减了消息占用或将消息归档。 */
    compacted: boolean;
    /** 本轮压缩历史消息所用的策略。 */
    strategy: CompactionStrategy;
    /** 排除已有摘要覆盖的消息后，待压缩的 token 数。 */
    beforeTokens: number;
    /** 压缩后保留的 token 数，仅在本轮生成滚动摘要时计入其渲染开销。 */
    afterTokens: number;
    /** 本轮归档的消息数，不包括后续为适配窗口而移除的消息。 */
    droppedCount: number;
    /** 可持久化的完整摘要，即使本轮没有足够空间注入摘要也会保留。 */
    summary?: CompactionSummary;
  };
}

/** 一次推理所需的有序消息、工具范围及预算记录。 */
export interface ModelContext {
  /** 按发送顺序排列的模型输入，首条已包含系统提示。 */
  messages: ModelMessage[];
  /** 后端不支持预填时实际发送的续写前缀，解析响应时据此去除完整回显。 */
  echoPrefix?: string;
  /** 本轮向模型列出的工具，执行前仍需通过策略和审批检查。 */
  tools: Tool[];
  /** 首条系统消息的原文，供调用方单独读取。 */
  systemPrompt: string;
  /** 用于上报上下文占用、记忆注入和历史压缩情况的快照。 */
  budget: ContextBudgetSnapshot;
  /** 本轮新归档的消息，供可选的模型摘要步骤使用。 */
  compactionArchivedBatch?: AgentMessage[];
  /** 根据本轮模型能力和可用工具选定的调用协议及工具列表。 */
  toolCalling: ToolCallingContext;
}
