import { reduceTask, taskText, type ActiveTaskContext } from "./activeTask";
import { messageRepository } from "../database/repository";
import { autoRecall, formatMemoryContextBlock } from "../memory/inject";
import { skillRegistry } from "../skills/registry";
import { toolRegistry } from "../tools/registry";
import type { InferencePolicy } from "../models/policy";
import type { ModelMessage } from "../models/types";
import type { Tool } from "../tools/types";
import {
  compactMessages,
  estimateMessagesTokens,
  sliceUncompactedMessages,
  formatCompactionSummary,
  truncateTextToTokens,
  type CompactionStrategy,
  type CompactionSummary
} from "./compactor";
import type { RunState } from "./state";

export interface ContextBuildOptions {
  isCloudModel?: boolean;
  contextWindow?: number;
  enableMemoryRecall?: boolean;
}

export interface ContextBudgetSnapshot {
  contextWindow: number;
  estimatedTokens: number;
  utilization: number;
  breakdown: {
    system: number;
    summary: number;
    conversation: number;
    memory: number;
  };
  injectedMemoryIds: string[];
  injectedMemoryKinds: string[];
  compaction: {
    compacted: boolean;
    strategy: CompactionStrategy;
    beforeTokens: number;
    afterTokens: number;
    droppedCount: number;
    summary?: CompactionSummary;
  };
}

export interface ModelContext {
  messages: ModelMessage[];
  tools: Tool[];
  systemPrompt: string;
  budget: ContextBudgetSnapshot;
}

export class ContextBudgetExceededError extends Error {
  constructor(
    public readonly estimatedTokens: number,
    public readonly availableInputBudget: number,
    public readonly contextWindow: number
  ) {
    super(
      `Context budget exceeded: required ${estimatedTokens} tokens exceeds available input budget ${availableInputBudget} (window=${contextWindow}).`
    );
    this.name = "ContextBudgetExceededError";
  }
}

const DEFAULT_CONTEXT_WINDOW = 32768;

export class ConstraintRestoreError extends Error {
  constructor() {
    super("Unable to restore active constraints from the original messages.");
    this.name = "ConstraintRestoreError";
  }
}

// Only unusually large sets of rules need replay. A warm run usually has all
// source messages. A resumed run keeps only the tail in memory.
function restoreConstraints(state: RunState, summary: CompactionSummary): string[] {
  const boundary = summary.compactedUpToMessageId;
  let messages = state.messages;
  let end = messages.findIndex(m => m.id === boundary);
  if (end < 0 || end + 1 < summary.messageCount) {
    messages = messageRepository.getMessagesForRun(state.id);
    end = messages.findIndex(m => m.id === boundary);
  }
  if (end < 0 || end + 1 < summary.messageCount) {
    throw new ConstraintRestoreError();
  }
  return reduceTask(messages.slice(0, end + 1)).task.constraints;
}

// Reduce supporting material before touching the subject. Truncating the
// serialized envelope can otherwise leave only the opening tag and footer.
function renderActiveTask(task: ActiveTaskContext, budget = Infinity): string {
  const view = { ...task, supplements: [...task.supplements] };
  const render = () => `<active_task trust="untrusted_user_input">\n${taskText(view, false)}\n</active_task>`;
  let text = render();
  let overflow = estimateMessagesTokens([{ content: text }]) - budget;
  while (overflow > 0 && view.supplements.length) {
    const largest = view.supplements.reduce((a, b) => a.length >= b.length ? a : b);
    const idx = view.supplements.indexOf(largest);
    const room = estimateMessagesTokens([{ content: largest }]) - overflow;
    if (room < 32) view.supplements.splice(idx, 1);
    else view.supplements[idx] = truncateTextToTokens(largest, room);
    text = render();
    overflow = estimateMessagesTokens([{ content: text }]) - budget;
  }
  if (overflow <= 0) return text;
  const room = estimateMessagesTokens([{ content: view.request }]) - overflow;
  view.request = truncateTextToTokens(view.request, Math.max(64, room));
  return render();
}

const BASE_SYSTEM = `You are Zora, a local-first automation agent.
You may call tools when needed. Prefer concise answers.
When you need a tool, emit exactly one block in this form (and nothing else before it):
<<<tool_call>>>
{"name":"tool.name","input":{...}}
<<<end>>>
When you have enough information, reply with the final answer as plain text (no tool_call block).
Never invent tool results; wait for observations.`;

const SIMPLE_SYSTEM = `You are Zora, a local-first assistant.
Answer the user directly in clear, concise language.
Do not call tools. Do not emit tool_call blocks. Do not pretend to access the local filesystem.`;

/** Injected when simple task + model cannot disable thinking via API. */
export const NO_THINK_PROMPT = `【简单任务】无需深度思考、无需推理过程，直接简短回答用户。不要输出思考步骤。
[Task mode: simple] Do not use chain-of-thought or deep thinking. Final answer only.`;

function fitConversationToBudget(
  conversationMessages: ModelMessage[],
  budgetTokens: number,
  protectedMsgs: Set<ModelMessage>,
  toolPairs: Map<ModelMessage, ModelMessage>,
  latestResult?: ModelMessage,
  archivedTask?: { message: ModelMessage; task: ActiveTaskContext }
): void {

  // Drop oldest unprotected messages first so active user instructions are preserved
  while (
    conversationMessages.length > 1 &&
    estimateMessagesTokens(conversationMessages) > budgetTokens
  ) {
    const dropIdx = conversationMessages.findIndex(m => !protectedMsgs.has(m));
    if (dropIdx < 0) break;
    const [removed] = conversationMessages.splice(dropIdx, 1);
    const result = toolPairs.get(removed!);
    if (result) conversationMessages.splice(conversationMessages.indexOf(result), 1);
  }

  let total = estimateMessagesTokens(conversationMessages);
  if (total <= budgetTokens) return;

  const ranked = conversationMessages
    .map((m, idx) => ({ idx, tokens: estimateMessagesTokens([m]) }))
    .sort((a, b) => {
      const priority = (idx: number) => conversationMessages[idx] === latestResult ? 0 : 1;
      return priority(a.idx) - priority(b.idx) || b.tokens - a.tokens;
    });

  for (const entry of ranked) {
    if (total <= budgetTokens) break;
    const msg = conversationMessages[entry.idx]!;
    if (typeof msg.content !== "string") continue;
    const overflow = total - budgetTokens;
    // Leave enough space for the source, pagination cursor and a body excerpt.
    const minimum = msg === latestResult ? 128 : 32;
    const targetMsgTokens = Math.max(minimum, entry.tokens - overflow);
    msg.content = msg === archivedTask?.message
      ? renderActiveTask(archivedTask.task, targetMsgTokens)
      : truncateTextToTokens(msg.content, targetMsgTokens);
    total = estimateMessagesTokens(conversationMessages);
  }
}

export class ContextBuilder {
  build(
    state: RunState,
    policy?: InferencePolicy,
    extra?: ContextBuildOptions
  ): ModelContext {
    return this.buildInternal(state, {
      allowTools: policy?.allowTools !== false,
      promptSuppressThinking: policy?.promptSuppressThinking === true,
      ...extra
    });
  }

  buildSimple(
    state: RunState,
    policy?: InferencePolicy,
    extra?: ContextBuildOptions
  ): ModelContext {
    return this.buildInternal(state, {
      allowTools: false,
      promptSuppressThinking: policy?.promptSuppressThinking === true,
      ...extra
    });
  }

  private buildInternal(
    state: RunState,
    options: {
      allowTools: boolean;
      promptSuppressThinking: boolean;
    } & ContextBuildOptions
  ): ModelContext {
    const tools = options.allowTools ? toolRegistry.listTools() : [];
    const contextWindow =
      options.contextWindow ?? state.contextWindow ?? DEFAULT_CONTEXT_WINDOW;

    // Slot 1 & 2: Trusted static system prefix + active skill policy ONLY
    const prefixParts: string[] = [
      options.allowTools ? BASE_SYSTEM : SIMPLE_SYSTEM
    ];

    if (options.promptSuppressThinking) {
      prefixParts.push(NO_THINK_PROMPT);
    }

    if (options.allowTools && state.activeSkillId) {
      const skill = skillRegistry.getSkill(state.activeSkillId);
      if (skill?.instructions) {
        prefixParts.push(
          `Skill instructions for "${skill.metadata.name}":\n\n${skill.instructions}\n\nFollow the skill safety and workflow rules.`
        );
      }
    }

    if (state.privacyMode === "local_only") {
      prefixParts.push(
        "Privacy mode is local_only. Do not suggest uploading private files to cloud services."
      );
    }

    const systemPrompt = prefixParts.join("\n\n");
    const systemMsg: ModelMessage = { role: "system", content: systemPrompt };
    const systemTokens = estimateMessagesTokens([systemMsg]);

    // Reserve output headroom; fail loudly if trusted system prompt alone exceeds input budget
    const outputReserve = Math.min(
      4096,
      Math.max(512, Math.round(contextWindow * 0.12))
    );
    const availableInputBudget = Math.max(0, contextWindow - outputReserve);
    if (systemTokens >= availableInputBudget) {
      throw new ContextBudgetExceededError(
        systemTokens,
        availableInputBudget,
        contextWindow
      );
    }

    const remainingAfterSystem = availableInputBudget - systemTokens;
    const summaryCap = Math.min(
      Math.floor(remainingAfterSystem * 0.30),
      1024
    );
    // Optional history and recall must not consume the space needed by the live turn.
    const messageBudgetTokens = remainingAfterSystem;

    // Slot 4: 3-Stage progressive compaction over uncompacted conversation + tool history
    const compaction = compactMessages(state.messages, {
      messageBudgetTokens,
      existingSummary: state.compactionSummary
    });

    const messages: ModelMessage[] = [systemMsg];
    const conversationMessages: ModelMessage[] = [];

    const history = compaction.summary;
    const tail = sliceUncompactedMessages(state.messages, history);
    const { task, continuesHistory, constraintsOverflow } = reduceTask(tail, history);
    if (history && constraintsOverflow) {
      task.constraints = [...new Set([...restoreConstraints(state, history), ...task.constraints])];
    }
    const protectedSet = new Set<ModelMessage>();
    const instructionSources: ModelMessage[] = [];
    let archivedTask: { message: ModelMessage; task: ActiveTaskContext } | undefined;
    let summaryMsg: ModelMessage | null = null;
    if (history && summaryCap >= 80) {
      summaryMsg = { role: "user", content: formatCompactionSummary(history, summaryCap, false) };
      conversationMessages.push(summaryMsg);
    }

    // Only restore the archived part of the current task. Its live additions
    // already appear below, in their original order and with their original role.
    if (history && continuesHistory) {
      const archived = reduceTask([], history).task;
      if (archived.request) {
        const activeTaskMsg: ModelMessage = {
          role: "user",
          content: renderActiveTask(archived)
        };
        archivedTask = { message: activeTaskMsg, task: archived };
        instructionSources.push(activeTaskMsg);
        protectedSet.add(activeTaskMsg);
        conversationMessages.push(activeTaskMsg);
      }
    }

    const coveredToolCallIds = new Set<string>();
    for (const action of compaction.summary?.completedActions ?? []) {
      if (action.toolCallId) coveredToolCallIds.add(action.toolCallId);
    }
    for (const action of compaction.summary?.deniedActions ?? []) {
      if (action.toolCallId) coveredToolCallIds.add(action.toolCallId);
    }

    const toolPairs = new Map<ModelMessage, ModelMessage>();
    let latestResult: ModelMessage | undefined;
    let latestUserMsg: ModelMessage | null = null;
    for (const msg of compaction.messages) {
      if (msg.role === "system") continue;
      if (msg.toolCallId) coveredToolCallIds.add(msg.toolCallId);
      if (msg.role === "tool") {
        if (!options.allowTools) continue;
        const call = conversationMessages.at(-1);
        latestResult = {
          role: "user",
          content: `[tool_result name=${msg.toolName ?? "unknown"} id=${msg.toolCallId ?? ""} status=${msg.toolStatus ?? "unknown"}]\n${msg.content}`
        };
        if (call?.role === "assistant") toolPairs.set(call, latestResult);
        conversationMessages.push(latestResult);
        continue;
      }
      const role: "user" | "assistant" =
        msg.role === "assistant" ? "assistant" : "user";
      const modelMsg: ModelMessage = { role, content: msg.content };
      if (role === "user") {
        latestUserMsg = modelMsg;
        if (task.sourceMessageIds.includes(msg.id)) {
          protectedSet.add(modelMsg);
          instructionSources.push(modelMsg);
        }
      }
      conversationMessages.push(modelMsg);
    }

    // Only inject uncovered observations (avoid duplicating tool results already in messages/summary)
    let obsMsg: ModelMessage | null = null;
    if (options.allowTools) {
      const uncoveredObs = state.observations
        .slice(-5)
        .filter((o) => !o.toolCallId || !coveredToolCallIds.has(o.toolCallId));
      if (uncoveredObs.length > 0) {
        const obsText = uncoveredObs.map((o) => `- (${o.kind}) ${o.summary}`).join("\n");
        obsMsg = {
          role: "user",
          content: `Recent observations:\n${obsText}`
        };
        conversationMessages.push(obsMsg);
      }
    }

    // Slot 5: Dynamic Turn Envelope (Auto-Recall memories placed near tail for prefix cache reuse)
    let injectedMemoryIds: string[] = [];
    let injectedMemoryKinds: string[] = [];
    let injectedMemoryMsg: ModelMessage | null = null;

    if (options.enableMemoryRecall !== false) {
      const lastUserText =
        [...state.messages].reverse().find((m) => m.role === "user")?.content ?? "";
      if (lastUserText.trim().length > 0) {
        const recall = autoRecall(lastUserText, {
          isCloudModel: options.isCloudModel
        });
        if (recall.block.hits.length > 0) {
          const memBlockText = formatMemoryContextBlock(recall.block.hits);
          injectedMemoryIds = recall.block.hits.map((h) => h.id);
          injectedMemoryKinds = recall.block.hits.map((h) => h.kind);
          injectedMemoryMsg = { role: "user", content: memBlockText };

          // Place immediately before the latest user message (dynamic suffix)
          const lastUserIdx = latestUserMsg
            ? conversationMessages.indexOf(latestUserMsg)
            : (summaryMsg ? 1 : 0);
          if (lastUserIdx >= 0) {
            conversationMessages.splice(lastUserIdx, 0, injectedMemoryMsg);
          } else {
            conversationMessages.push(injectedMemoryMsg);
          }
        }
      }
    }

    // Only real user instructions can satisfy a rule. Tool output, summaries
    // and memory are also encoded as user messages, but are not authoritative.
    const missingConstraints = () => {
      const missing = task.constraints.filter(rule => !instructionSources.some(m =>
        typeof m.content === "string" && m.content.includes(rule)
      ));
      return missing.length ? [{
        role: "user" as const,
        content: "Active constraints:\n" + missing.map(rule => "- " + rule).join("\n")
      }] : [];
    };
    let required = missingConstraints();
    let conversationBudget = remainingAfterSystem - estimateMessagesTokens(required);
    // Keep required rules outside all truncation passes. Recheck after fitting
    // in case the only visible copy was in the middle of a long user message.
    if (estimateMessagesTokens(conversationMessages) > conversationBudget) {
      // 1. Drop dynamic recalled memories first
      if (injectedMemoryMsg) {
        const memIdx = conversationMessages.indexOf(injectedMemoryMsg);
        if (memIdx >= 0) conversationMessages.splice(memIdx, 1);
        injectedMemoryMsg = null;
        injectedMemoryIds = [];
        injectedMemoryKinds = [];
      }

      // 2. Drop redundant Recent observations before squeezing summary or user messages
      if (
        obsMsg &&
        estimateMessagesTokens(conversationMessages) > conversationBudget
      ) {
        const obsIdx = conversationMessages.indexOf(obsMsg);
        if (obsIdx >= 0) conversationMessages.splice(obsIdx, 1);
        obsMsg = null;
      }

      if (summaryMsg && estimateMessagesTokens(conversationMessages) > conversationBudget) {
        const room = conversationBudget - estimateMessagesTokens(
          conversationMessages.filter(m => m !== summaryMsg)
        );
        if (history && room >= 80) {
          summaryMsg.content = formatCompactionSummary(history, room, false);
        } else {
          conversationMessages.splice(conversationMessages.indexOf(summaryMsg), 1);
          summaryMsg = null;
        }
      }
      if (latestUserMsg) protectedSet.add(latestUserMsg);
      if (latestResult) {
        protectedSet.add(latestResult);
        for (const [call, result] of toolPairs) {
          if (result === latestResult) protectedSet.add(call);
        }
      }
      for (;;) {
        fitConversationToBudget(conversationMessages, conversationBudget, protectedSet, toolPairs, latestResult, archivedTask);
        required = missingConstraints();
        const remaining = remainingAfterSystem - estimateMessagesTokens(required);
        if (remaining >= conversationBudget) break;
        conversationBudget = remaining;
      }
    }

    conversationMessages.splice(summaryMsg ? 1 : 0, 0, ...required);
    messages.push(...conversationMessages);

    const estimatedTokens = estimateMessagesTokens(messages);
    if (estimatedTokens > availableInputBudget) {
      throw new ContextBudgetExceededError(
        estimatedTokens,
        availableInputBudget,
        contextWindow
      );
    }

    const summaryTokens = summaryMsg ? estimateMessagesTokens([summaryMsg]) : 0;
    const memoryTokens = injectedMemoryMsg
      ? estimateMessagesTokens([injectedMemoryMsg])
      : 0;
    const conversationTokens = Math.max(
      0,
      estimatedTokens - systemTokens - summaryTokens - memoryTokens
    );
    const utilization = Number(
      Math.min(1, estimatedTokens / Math.max(1, contextWindow)).toFixed(4)
    );

    return {
      messages,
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
          memory: memoryTokens
        },
        injectedMemoryIds,
        injectedMemoryKinds,
        compaction: {
          compacted: compaction.compacted,
          strategy: compaction.strategy,
          beforeTokens: compaction.beforeTokens,
          afterTokens: compaction.afterTokens,
          droppedCount: compaction.droppedCount,
          summary: compaction.summary
        }
      }
    };
  }
}

export const contextBuilder = new ContextBuilder();
