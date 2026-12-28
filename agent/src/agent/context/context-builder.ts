import { t } from '../../i18n/locale';
import { autoRecall, formatMemoryContextBlock } from '../../memory/inject';
import { promptBuilder } from './prompt/prompt-builder';
import { capabilityResolver } from './prompt/capability-resolver';
import type { InferencePolicy } from '../../models/policy';
import type { ModelMessage } from '../../models/types';
import type { RunState } from '../run/state';
import { dropUnprotectedMessages, fitProtectedMessagesToBudget } from '../utils/message-budget';
import { formatUserModelContent } from '../utils/user-message-formatter';
import {
  compactMessages,
  estimateMessagesTokens,
  estimateTokens,
  formatCompactionSummary,
  truncateTextToTokens,
} from './compactor';
import type { ContextBuildOptions, ModelContext } from './types';

const MAX_RECENT_IMAGE_MESSAGES = 2;

/** 输入预算无法容纳必要内容时抛出，调用方可在发起模型请求前终止本轮。 */
export class ContextBudgetExceededError extends Error {
  /** 记录检查失败时的估算值和预算，生成本地化错误信息。 */
  constructor(
    /** 触发预算检查失败的输入 token 估算值。 */
    public readonly estimatedTokens: number,
    /** 从完整窗口扣除输出预留量后可用于输入的 token 数。 */
    public readonly availableInputBudget: number,
    /** 本次请求采用的完整上下文窗口大小，单位为 token。 */
    public readonly contextWindow: number,
  ) {
    super(
      t('agent.context', estimatedTokens, availableInputBudget, contextWindow),
    );
    this.name = 'ContextBudgetExceededError';
  }
}

const DEFAULT_CONTEXT_WINDOW = 32768;

export { NO_THINK_PROMPT } from './prompt/prompt-builder';
export type { ContextBuildOptions, ContextBudgetSnapshot, ModelContext } from './types';

/** 从运行快照组装模型输入，按预算压缩历史并读取近期图片和可选的长期记忆。 */
export class ContextBuilder {
  /**
   * 按当前策略和技能范围选择工具，组装本轮上下文。由调用方保存返回的摘要。
   * @throws {@link ContextBudgetExceededError} 输入预算不足以保留必要内容时抛出。
   */
  build(
    state: RunState,
    policy?: InferencePolicy,
    extra?: ContextBuildOptions,
  ): ModelContext {
    return this.buildInternal(state, policy, extra, false);
  }

  /**
   * 为直接回答组装上下文，省略工具目录、独立的工具结果消息及观察记录。
   * @throws {@link ContextBudgetExceededError} 输入预算不足以保留必要内容时抛出。
   */
  buildSimple(
    state: RunState,
    policy?: InferencePolicy,
    extra?: ContextBuildOptions,
  ): ModelContext {
    return this.buildInternal(state, policy, extra, true);
  }

  /** 先预留输出与续写空间，再裁剪历史，最后按实际组装的消息重新校验预算。 */
  private buildInternal(
    state: RunState,
    policy: InferencePolicy | undefined,
    options: ContextBuildOptions = {},
    direct: boolean,
  ): ModelContext {
    const contextWindow =
      options.contextWindow ?? state.contextWindow ?? DEFAULT_CONTEXT_WINDOW;
    const { systemPrompt, tools, toolCallingContext } = promptBuilder.build({
      state, policy, direct, contextWindow,
      snapshot: capabilityResolver.resolve(state, options.backend),
    });
    const includeToolHistory = !direct && policy?.allowTools !== false;
    const systemMsg: ModelMessage = { role: 'system', content: systemPrompt };
    // Reserve the entire reference outside compressible history. Never promote imported text to system role.
    const prefix: ModelMessage[] = [systemMsg];
    if (state.skill) prefix.push({ role: 'user', content: '[Skill reference, lower priority] ' +
      JSON.stringify({ id: state.skill.metadata.id, instructions: state.skill.instructions }) });
    const systemTokens = estimateMessagesTokens(prefix);

    const outputReserve = Math.min(
      4096,
      Math.max(512, Math.round(contextWindow * 0.12)),
    );
    const availableInputBudget = Math.max(0, contextWindow - outputReserve);
    // Keep continuation instructions and unfinished text out of rolling summaries.
    const continuation: ModelMessage[] = [];
    if (options.replyPrefix && !options.backend?.supportsAssistantPrefill) {
      continuation.push({
        role: 'user',
        content: 'Continue the unfinished assistant reply from its exact ending. Output only the continuation. Preserve formatting and do not repeat text or completed actions.',
      });
    }
    const fixedTokens = systemTokens + estimateMessagesTokens(continuation);
    if (fixedTokens >= availableInputBudget) {
      throw new ContextBudgetExceededError(
        fixedTokens,
        availableInputBudget,
        contextWindow,
      );
    }

    // Initially reserve at most half the window for a long reply. Measure the
    // actual room left once images and formatted tool results are accounted for.
    const room = availableInputBudget - fixedTokens;
    const replyTokens = options.replyPrefix ? 4 + estimateTokens(options.replyPrefix) : 0;
    const remainingAfterSystem = room - Math.min(replyTokens, Math.floor(room / 2));
    const summaryCap = Math.min(Math.floor(remainingAfterSystem * 0.30), 1024);

    // The thread snapshot includes the current run. Keep direct image inputs private,
    // and render tool-only assistant turns for the model without changing stored text.
    const historyMessages = state.messages.map((message) => {
      if (message.directImage) return { ...message, content: t('agent.imageRequest'), attachments: undefined };
      if (message.role === 'assistant' && message.toolName && !message.content.trim()) {
        return { ...message, content: `Calling tool ${message.toolName}…` };
      }
      return message;
    });
    const compaction = compactMessages(historyMessages, {
      messageBudgetTokens: remainingAfterSystem,
      existingSummary: state.compactionSummary,
    });

    const messages: ModelMessage[] = [...prefix];
    const conversationMessages: ModelMessage[] = [];
    const history = compaction.summary;

    // Tier 4: Low-trust rolling summary (single user reference block; never fake assistant ack)
    let summaryMsg: ModelMessage | null = null;
    if (history && summaryCap >= 80) {
      summaryMsg = {
        role: 'user',
        content: formatCompactionSummary(history, summaryCap),
      };
      conversationMessages.push(summaryMsg);
    }

    const coveredToolCallIds = new Set<string>();
    for (const action of history?.facts.completedActions ?? []) {
      if (action.toolCallId) coveredToolCallIds.add(action.toolCallId);
    }
    for (const action of history?.facts.deniedActions ?? []) {
      if (action.toolCallId) coveredToolCallIds.add(action.toolCallId);
    }

    // Tier 2/3/5: Active request, latest tool call/result, and recent turns
    const toolPairs = new Map<ModelMessage, ModelMessage>();
    let latestResult: ModelMessage | undefined;
    let latestUserMsg: ModelMessage | null = null;

    const imageMsgIndices: number[] = [];
    for (let i = 0; i < compaction.messages.length; i++) {
      const m = compaction.messages[i]!;
      if (m.role === 'user' && m.attachments?.some((a) => a.kind === 'image')) {
        imageMsgIndices.push(i);
      }
    }
    const recentImageUserMsgIndices = new Set(
      imageMsgIndices.slice(-MAX_RECENT_IMAGE_MESSAGES),
    );

    for (let i = 0; i < compaction.messages.length; i++) {
      const msg = compaction.messages[i]!;
      if (msg.role === 'system') continue;
      if (msg.toolCallId) coveredToolCallIds.add(msg.toolCallId);
      if (msg.role === 'tool') {
        if (!includeToolHistory) continue;
        const call = conversationMessages.at(-1);
        latestResult = {
          role: 'user',
          content: `[tool_result name=${msg.toolName ?? 'unknown'} id=${msg.toolCallId ?? ''} status=${msg.toolStatus ?? 'unknown'}]\n${msg.content}`,
        };
        if (call?.role === 'assistant') toolPairs.set(call, latestResult);
        conversationMessages.push(latestResult);
        continue;
      }
      const role: 'user' | 'assistant' =
        msg.role === 'assistant' ? 'assistant' : 'user';
      const content =
        role === 'user'
          ? formatUserModelContent(msg, recentImageUserMsgIndices.has(i))
          : msg.content;
      const modelMsg: ModelMessage = { role, content };
      if (role === 'user') {
        latestUserMsg = modelMsg;
      }
      conversationMessages.push(modelMsg);
    }

    // Tier 6a: Uncovered observations (only when not already covered by compacted messages/facts)
    let obsMsg: ModelMessage | null = null;
    if (includeToolHistory) {
      const uncoveredObs = state.observations
        .slice(-5)
        .filter((o) => !o.toolCallId || !coveredToolCallIds.has(o.toolCallId));
      if (uncoveredObs.length > 0) {
        obsMsg = {
          role: 'user',
          content: `Recent observations:\n${uncoveredObs
            .map((o) => `- (${o.kind}) ${o.summary}`)
            .join('\n')}`,
        };
        conversationMessages.push(obsMsg);
      }
    }

    // Tier 6b: Auto-recalled long-term memory placed before the latest user message
    let injectedMemoryIds: string[] = [];
    let injectedMemoryKinds: string[] = [];
    let injectedMemoryMsg: ModelMessage | null = null;

    if (options.enableMemoryRecall !== false) {
      const lastUserText =
        [...state.messages].reverse().find((m) => m.role === 'user')?.content ?? '';
      if (lastUserText.trim().length > 0) {
        const recall = autoRecall(lastUserText, {
          isCloudModel: options.isCloudModel,
        });
        if (recall.block.hits.length > 0) {
          injectedMemoryIds = recall.block.hits.map((h) => h.id);
          injectedMemoryKinds = recall.block.hits.map((h) => h.kind);
          injectedMemoryMsg = {
            role: 'user',
            content: formatMemoryContextBlock(recall.block.hits),
          };

          const lastUserIdx = latestUserMsg
            ? conversationMessages.indexOf(latestUserMsg)
            : summaryMsg
              ? 1
              : 0;
          if (lastUserIdx >= 0) {
            conversationMessages.splice(lastUserIdx, 0, injectedMemoryMsg);
          } else {
            conversationMessages.push(injectedMemoryMsg);
          }
        }
      }
    }

    // Runtime-enforced 6-tier budget fit
    if (estimateMessagesTokens(conversationMessages) > remainingAfterSystem) {
      // 1. Shed recalled memories
      if (injectedMemoryMsg) {
        const idx = conversationMessages.indexOf(injectedMemoryMsg);
        if (idx >= 0) conversationMessages.splice(idx, 1);
        injectedMemoryMsg = null;
        injectedMemoryIds = [];
        injectedMemoryKinds = [];
      }

      // 2. Shed redundant Recent observations
      if (obsMsg && estimateMessagesTokens(conversationMessages) > remainingAfterSystem) {
        const idx = conversationMessages.indexOf(obsMsg);
        if (idx >= 0) conversationMessages.splice(idx, 1);
        obsMsg = null;
      }

      // 3. Protect summary, latest user instruction, and latest tool pair while shedding older history
      const protectedSet = new Set<ModelMessage>();
      if (summaryMsg) protectedSet.add(summaryMsg);
      if (latestUserMsg) protectedSet.add(latestUserMsg);
      if (latestResult) {
        protectedSet.add(latestResult);
        for (const [call, result] of toolPairs) {
          if (result === latestResult) protectedSet.add(call);
        }
      }

      dropUnprotectedMessages(
        conversationMessages,
        remainingAfterSystem,
        protectedSet,
        toolPairs,
      );

      // 4. Structurally shrink or shed summary before truncating active request / tool body
      if (summaryMsg && estimateMessagesTokens(conversationMessages) > remainingAfterSystem) {
        const room =
          remainingAfterSystem -
          estimateMessagesTokens(conversationMessages.filter((m) => m !== summaryMsg));
        if (history && room >= 80) {
          summaryMsg.content = formatCompactionSummary(history, room);
        } else {
          const idx = conversationMessages.indexOf(summaryMsg);
          if (idx >= 0) conversationMessages.splice(idx, 1);
          summaryMsg = null;
        }
      }

      // 5. Token-bound any remaining protected turns in priority order
      if (estimateMessagesTokens(conversationMessages) > remainingAfterSystem) {
        fitProtectedMessagesToBudget(
          conversationMessages,
          remainingAfterSystem,
          latestResult,
          latestUserMsg,
          summaryMsg,
        );
      }
    }

    messages.push(...conversationMessages);
    let echoPrefix: string | undefined;
    if (options.replyPrefix) {
      const used = fixedTokens + estimateMessagesTokens(conversationMessages);
      const limit = availableInputBudget - used;
      // A truncated reply needs space for the truncation marker and a usable tail.
      if (limit < Math.min(96, replyTokens)) {
        throw new ContextBudgetExceededError(used + replyTokens, availableInputBudget, contextWindow);
      }
      const content = truncateTextToTokens(options.replyPrefix, limit);
      if (!options.backend?.supportsAssistantPrefill) echoPrefix = content;
      messages.push({ role: 'assistant', content }, ...continuation);
    }

    const estimatedTokens = estimateMessagesTokens(messages);
    if (estimatedTokens > availableInputBudget) {
      throw new ContextBudgetExceededError(
        estimatedTokens,
        availableInputBudget,
        contextWindow,
      );
    }

    const summaryTokens = summaryMsg ? estimateMessagesTokens([summaryMsg]) : 0;
    const memoryTokens = injectedMemoryMsg
      ? estimateMessagesTokens([injectedMemoryMsg])
      : 0;
    const conversationTokens = Math.max(
      0,
      estimatedTokens - systemTokens - summaryTokens - memoryTokens,
    );
    const utilization = Number(
      Math.min(1, estimatedTokens / Math.max(1, contextWindow)).toFixed(4),
    );

    return {
      messages,
      echoPrefix,
      tools,
      systemPrompt,
      budget: {
        contextWindow,
        estimatedTokens,
        utilization,
        breakdown: {
          system: systemTokens,
          summary: summaryTokens,
          conversation: conversationTokens,
          memory: memoryTokens,
        },
        injectedMemoryIds,
        injectedMemoryKinds,
        compaction: {
          compacted: compaction.compacted,
          strategy: compaction.strategy,
          beforeTokens: compaction.beforeTokens,
          afterTokens: compaction.afterTokens,
          droppedCount: compaction.droppedCount,
          summary: compaction.summary,
        },
      },
      compactionArchivedBatch: compaction.archivedBatch,
      toolCalling: toolCallingContext,
    };
  }
}

export const contextBuilder = new ContextBuilder();
