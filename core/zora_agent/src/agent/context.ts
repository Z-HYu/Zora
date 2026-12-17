import fs from "fs";
import path from "path";
import { autoRecall, formatMemoryContextBlock } from "../memory/inject";
import { skillRegistry } from "../skills/registry";
import { toolRegistry } from "../tools/registry";
import type { InferencePolicy } from "../models/policy";
import type { ContentPart, ModelMessage } from "../models/types";
import type { Tool } from "../tools/types";
import {
  compactMessages,
  estimateMessagesTokens,
  estimateTokens,
  formatCompactionSummary,
  truncateTextToTokens,
  type CompactionStrategy,
  type CompactionSummary
} from "./compactor";
import type { AgentMessage, MessageAttachment, RunState } from "./state";

const MAX_IMAGE_ATTACHMENT_BYTES = 10 * 1024 * 1024;
const MAX_IMAGES_PER_MESSAGE = 4;
const MAX_RECENT_IMAGE_MESSAGES = 2;

function resolveLocalAttachmentPath(att: MessageAttachment): string | undefined {
  const raw = (att.path ?? att.uri)?.trim();
  if (!raw) return undefined;
  if (/^(?:https?:|data:)/i.test(raw)) return undefined;
  if (raw.startsWith("file://")) {
    try {
      return decodeURIComponent(new URL(raw).pathname);
    } catch {
      return raw.slice("file://".length);
    }
  }
  return raw;
}

function formatUserModelContent(
  msg: AgentMessage,
  includeImageBytes: boolean
): string | ContentPart[] {
  const attachments = msg.attachments;
  if (!attachments || attachments.length === 0) {
    return msg.content;
  }

  const notes: string[] = [];
  const imageParts: Array<{ type: "image_url"; image_url: { url: string } }> = [];

  for (const att of attachments) {
    if (att.kind === "file") {
      notes.push(`[Attached file: ${att.name}${att.path ? ` (${att.path})` : ""}]`);
      continue;
    }

    if (!includeImageBytes || imageParts.length >= MAX_IMAGES_PER_MESSAGE) {
      notes.push(`[Attached image: ${att.name}${att.path ? ` (${att.path})` : ""}]`);
      continue;
    }

    const remoteOrDataUri = att.uri?.trim();
    if (remoteOrDataUri && /^(?:https?:\/\/|data:image\/)/i.test(remoteOrDataUri)) {
      imageParts.push({ type: "image_url", image_url: { url: remoteOrDataUri } });
      continue;
    }

    const localPath = resolveLocalAttachmentPath(att);
    if (!localPath) {
      notes.push(`[Attached image: ${att.name} (missing path)]`);
      continue;
    }

    try {
      if (!fs.existsSync(localPath)) {
        notes.push(`[Attached image: ${att.name} (file not found: ${localPath})]`);
        continue;
      }
      const stat = fs.statSync(localPath);
      if (!stat.isFile()) {
        notes.push(`[Attached image: ${att.name} (not a file)]`);
        continue;
      }
      if (stat.size > MAX_IMAGE_ATTACHMENT_BYTES) {
        notes.push(`[Attached image: ${att.name} (exceeds 10MB limit)]`);
        continue;
      }
      const ext = path.extname(localPath).toLowerCase();
      const mime =
        att.mime ||
        (ext === ".jpg" || ext === ".jpeg"
          ? "image/jpeg"
          : ext === ".webp"
            ? "image/webp"
            : ext === ".gif"
              ? "image/gif"
              : "image/png");
      const base64 = fs.readFileSync(localPath).toString("base64");
      imageParts.push({
        type: "image_url",
        image_url: { url: `data:${mime};base64,${base64}` }
      });
    } catch {
      notes.push(`[Attached image: ${att.name} (unreadable)]`);
    }
  }

  const combinedText = [msg.content.trim(), ...notes].filter(Boolean).join("\n\n");
  if (imageParts.length === 0) {
    return combinedText || msg.content;
  }

  return [
    { type: "text", text: combinedText || "请查看我上传的图片。" },
    ...imageParts
  ];
}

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
  compactionArchivedBatch?: AgentMessage[];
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

function formatToolDirectory(tools: Tool[]): string {
  const lines = tools.map((t) => {
    const props =
      t.inputSchema && typeof t.inputSchema === "object" && t.inputSchema.properties
        ? Object.keys(t.inputSchema.properties as Record<string, unknown>)
        : [];
    const req = new Set<string>(
      Array.isArray(t.inputSchema?.required) ? (t.inputSchema.required as string[]) : []
    );
    const sig = props.map((k) => (req.has(k) ? k : `${k}?`)).join(", ");
    const desc =
      t.description.length > 72 ? `${t.description.slice(0, 69)}...` : t.description;
    return `- ${t.name}(${sig}): ${desc}`;
  });
  return `Available tools:\n${lines.join("\n")}`;
}

/**
 * Truncates a formatted tool result while reserving dedicated budget for the actual
 * body evidence so headers, Artifact URIs, and pagination cursors cannot crowd it out.
 */
function truncateToolResultPreservingBody(content: string, maxTokens: number): string {
  if (4 + estimateTokens(content) <= maxTokens) return content;
  const lines = content.split("\n");
  const headerLines: string[] = [];
  let bodyStart = 0;
  while (
    bodyStart < lines.length &&
    bodyStart < 4 &&
    /^(?:\[(?:tool_result|source|tool_output_offloaded)\b|(?:path|charOffset|startLine|exitCode|hits)=)/.test(
      lines[bodyStart]!
    )
  ) {
    headerLines.push(lines[bodyStart]!);
    bodyStart += 1;
  }

  let bodyEnd = lines.length;
  let footerLine = "";
  if (
    bodyEnd > bodyStart &&
    /^(?:…\(truncated|\(Note:\s*reading\b)/.test(lines[bodyEnd - 1] ?? "")
  ) {
    footerLine = lines[bodyEnd - 1]!;
    bodyEnd -= 1;
  }

  const body = lines.slice(bodyStart, bodyEnd).join("\n");
  if (!body.trim()) {
    return truncateTextToTokens(content, maxTokens);
  }

  const headerBudget = Math.max(16, Math.floor(maxTokens * 0.38));
  let headerStr = headerLines.join("\n");
  if (headerStr && estimateTokens(headerStr) > headerBudget) {
    headerStr = truncateTextToTokens(headerStr, headerBudget);
  }

  const includeFooter = Boolean(footerLine && maxTokens >= 96);
  const metaParts = [headerStr, includeFooter ? footerLine : ""].filter(Boolean);
  const metaTokens = metaParts.length > 0 ? estimateTokens(metaParts.join("\n")) + 6 : 4;
  const bodyBudget = Math.max(24, maxTokens - metaTokens);
  let trimmedBody = truncateTextToTokens(body, bodyBudget);

  let assembled = [headerStr, trimmedBody, includeFooter ? footerLine : ""]
    .filter(Boolean)
    .join("\n");
  if (4 + estimateTokens(assembled) > maxTokens) {
    trimmedBody = truncateTextToTokens(
      body,
      Math.max(12, maxTokens - metaTokens - (4 + estimateTokens(assembled) - maxTokens))
    );
    assembled = [headerStr, trimmedBody].filter(Boolean).join("\n");
  }
  return assembled;
}

function dropUnprotectedMessages(
  conversationMessages: ModelMessage[],
  budgetTokens: number,
  protectedMsgs: Set<ModelMessage>,
  toolPairs: Map<ModelMessage, ModelMessage>
): void {
  while (
    conversationMessages.length > 1 &&
    estimateMessagesTokens(conversationMessages) > budgetTokens
  ) {
    const dropIdx = conversationMessages.findIndex((m) => !protectedMsgs.has(m));
    if (dropIdx < 0) break;
    const [removed] = conversationMessages.splice(dropIdx, 1);
    const result = toolPairs.get(removed!);
    if (result) {
      const resIdx = conversationMessages.indexOf(result);
      if (resIdx >= 0) conversationMessages.splice(resIdx, 1);
    }
  }
}

function fitProtectedMessagesToBudget(
  conversationMessages: ModelMessage[],
  budgetTokens: number,
  latestResult?: ModelMessage,
  latestUserMsg?: ModelMessage | null,
  summaryMsg?: ModelMessage | null
): void {
  let total = estimateMessagesTokens(conversationMessages);
  if (total <= budgetTokens) return;

  // Shed tokens in strict priority order: summary (0) < older/other (1) < latestResult (2) < latestUser (3)
  const ranked = conversationMessages
    .map((m, idx) => ({ idx, tokens: estimateMessagesTokens([m]) }))
    .sort((a, b) => {
      const priority = (idx: number) => {
        const m = conversationMessages[idx];
        if (m === latestUserMsg) return 3;
        if (m === latestResult) return 2;
        if (m === summaryMsg) return 0;
        return 1;
      };
      return priority(a.idx) - priority(b.idx) || b.tokens - a.tokens;
    });

  for (const entry of ranked) {
    if (total <= budgetTokens) break;
    const msg = conversationMessages[entry.idx]!;
    const overflow = total - budgetTokens;
    const minimum = msg === latestResult ? 128 : 32;
    if (typeof msg.content === "string") {
      const targetMsgTokens = Math.max(minimum, entry.tokens - overflow);
      msg.content =
        msg === latestResult
          ? truncateToolResultPreservingBody(msg.content, targetMsgTokens)
          : truncateTextToTokens(msg.content, targetMsgTokens);
    } else if (Array.isArray(msg.content)) {
      const nonTextTokens = estimateMessagesTokens([
        { role: msg.role, content: msg.content.filter((p) => p.type !== "text") }
      ]);
      const textBudget = Math.max(minimum, entry.tokens - overflow - nonTextTokens);
      msg.content = msg.content.map((p) =>
        p.type === "text" ? { ...p, text: truncateTextToTokens(p.text, textBudget) } : p
      );
    } else {
      continue;
    }
    total = estimateMessagesTokens(conversationMessages);
  }

  // Final tight pass if latestResult soft floor (128 tokens) exceeded an ultra-small window.
  if (total > budgetTokens && latestResult && typeof latestResult.content === "string") {
    const overflow = total - budgetTokens;
    const curTokens = estimateMessagesTokens([latestResult]);
    const tightTarget = Math.max(48, curTokens - overflow);
    if (tightTarget < curTokens) {
      latestResult.content = truncateToolResultPreservingBody(
        latestResult.content,
        tightTarget
      );
    }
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

    // Tier 1: Trusted system policies, compact tool directory & active skill rules
    const prefixParts: string[] = [
      options.allowTools ? BASE_SYSTEM : SIMPLE_SYSTEM
    ];

    if (options.allowTools && tools.length > 0) {
      prefixParts.push(formatToolDirectory(tools));
    }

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
    const summaryCap = Math.min(Math.floor(remainingAfterSystem * 0.30), 1024);

    // 3-Stage progressive compaction over uncompacted history
    const compaction = compactMessages(state.messages, {
      messageBudgetTokens: remainingAfterSystem,
      existingSummary: state.compactionSummary
    });

    const messages: ModelMessage[] = [systemMsg];
    const conversationMessages: ModelMessage[] = [];
    const history = compaction.summary;

    // Tier 4: Low-trust rolling summary (single user reference block; never fake assistant ack)
    let summaryMsg: ModelMessage | null = null;
    if (history && summaryCap >= 80) {
      summaryMsg = {
        role: "user",
        content: formatCompactionSummary(history, summaryCap)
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
      if (m.role === "user" && m.attachments?.some((a) => a.kind === "image")) {
        imageMsgIndices.push(i);
      }
    }
    const recentImageUserMsgIndices = new Set(
      imageMsgIndices.slice(-MAX_RECENT_IMAGE_MESSAGES)
    );

    for (let i = 0; i < compaction.messages.length; i++) {
      const msg = compaction.messages[i]!;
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
      const content =
        role === "user"
          ? formatUserModelContent(msg, recentImageUserMsgIndices.has(i))
          : msg.content;
      const modelMsg: ModelMessage = { role, content };
      if (role === "user") {
        latestUserMsg = modelMsg;
      }
      conversationMessages.push(modelMsg);
    }

    // Tier 6a: Uncovered observations (only when not already covered by compacted messages/facts)
    let obsMsg: ModelMessage | null = null;
    if (options.allowTools) {
      const uncoveredObs = state.observations
        .slice(-5)
        .filter((o) => !o.toolCallId || !coveredToolCallIds.has(o.toolCallId));
      if (uncoveredObs.length > 0) {
        obsMsg = {
          role: "user",
          content: `Recent observations:\n${uncoveredObs
            .map((o) => `- (${o.kind}) ${o.summary}`)
            .join("\n")}`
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
        [...state.messages].reverse().find((m) => m.role === "user")?.content ?? "";
      if (lastUserText.trim().length > 0) {
        const recall = autoRecall(lastUserText, {
          isCloudModel: options.isCloudModel
        });
        if (recall.block.hits.length > 0) {
          injectedMemoryIds = recall.block.hits.map((h) => h.id);
          injectedMemoryKinds = recall.block.hits.map((h) => h.kind);
          injectedMemoryMsg = {
            role: "user",
            content: formatMemoryContextBlock(recall.block.hits)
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
        toolPairs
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
          summaryMsg
        );
      }
    }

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
      },
      compactionArchivedBatch: compaction.archivedBatch
    };
  }
}

export const contextBuilder = new ContextBuilder();
