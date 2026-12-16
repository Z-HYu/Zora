import { autoRecall, formatMemoryContextBlock } from "../memory/inject";
import { skillRegistry } from "../skills/registry";
import { toolRegistry } from "../tools/registry";
import type { InferencePolicy } from "../models/policy";
import type { ModelMessage } from "../models/types";
import type { Tool } from "../tools/types";
import {
  compactMessages,
  estimateMessagesTokens,
  estimateTokens,
  formatCompactionSummary,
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

const DEFAULT_CONTEXT_WINDOW = 32768;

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

    // Slot 1 & 2: Cache-friendly static system prefix + active skill policy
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
    const systemTokens = estimateTokens(systemPrompt) + 4;

    // Reserve output headroom + dynamic memory envelope before computing history budget
    const outputReserve = Math.min(4096, Math.max(512, Math.round(contextWindow * 0.12)));
    const messageBudgetTokens = Math.max(
      256,
      contextWindow - systemTokens - outputReserve - 512
    );

    // Slot 4: 3-Stage progressive compaction over conversation + tool history
    const compaction = compactMessages(state.messages, {
      messageBudgetTokens,
      existingSummary: state.compactionSummary
    });

    const messages: ModelMessage[] = [{ role: "system", content: systemPrompt }];

    // Slot 3: Rolling compaction summary (kept near top, mutates only on compaction)
    let summaryTokens = 0;
    if (compaction.summary) {
      const summaryText = formatCompactionSummary(compaction.summary);
      summaryTokens = estimateTokens(summaryText) + 4;
      messages.push({ role: "system", content: summaryText });
    }

    const conversationMessages: ModelMessage[] = [];
    for (const msg of compaction.messages) {
      if (msg.role === "system") continue;
      if (msg.role === "tool") {
        if (!options.allowTools) continue;
        conversationMessages.push({
          role: "user",
          content: `[tool_result name=${msg.toolName ?? "unknown"} id=${msg.toolCallId ?? ""}]\n${msg.content}`
        });
        continue;
      }
      conversationMessages.push({
        role: msg.role === "assistant" ? "assistant" : "user",
        content: msg.content
      });
    }

    if (options.allowTools) {
      const recentObs = state.observations.slice(-5);
      if (recentObs.length > 0) {
        const lastMsg = compaction.messages[compaction.messages.length - 1];
        const lastIsTool = lastMsg?.role === "tool";
        if (!lastIsTool) {
          const obsText = recentObs.map((o) => `- (${o.kind}) ${o.summary}`).join("\n");
          conversationMessages.push({
            role: "user",
            content: `Recent observations:\n${obsText}`
          });
        }
      }
    }

    const conversationTokens = estimateMessagesTokens(conversationMessages);

    // Slot 5: Dynamic Turn Envelope (Auto-Recall memories placed near tail for prefix cache reuse)
    let memoryTokens = 0;
    let injectedMemoryIds: string[] = [];
    let injectedMemoryKinds: string[] = [];

    if (options.enableMemoryRecall !== false) {
      const lastUserText =
        [...state.messages].reverse().find((m) => m.role === "user")?.content ?? "";
      if (lastUserText.trim().length > 0) {
        const recall = autoRecall(lastUserText, {
          isCloudModel: options.isCloudModel
        });
        if (recall.block.hits.length > 0) {
          const memBlockText = formatMemoryContextBlock(recall.block.hits);
          memoryTokens = estimateTokens(memBlockText) + 4;
          injectedMemoryIds = recall.block.hits.map((h) => h.id);
          injectedMemoryKinds = recall.block.hits.map((h) => h.kind);

          // Place immediately before the latest user message (dynamic suffix)
          const lastUserIdx = conversationMessages.findLastIndex(
            (m) => m.role === "user"
          );
          if (lastUserIdx >= 0) {
            conversationMessages.splice(lastUserIdx, 0, {
              role: "user",
              content: memBlockText
            });
          } else {
            conversationMessages.push({ role: "user", content: memBlockText });
          }
        }
      }
    }

    messages.push(...conversationMessages);

    const estimatedTokens =
      systemTokens + summaryTokens + conversationTokens + memoryTokens;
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
