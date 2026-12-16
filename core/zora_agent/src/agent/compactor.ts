import type { AgentMessage } from "./state";

export interface CompactionSummary {
  goal: string;
  decisions: string[];
  filesTouched: string[];
  openIssues: string[];
  messageCount: number;
  compactedUpToMessageId?: string;
  updatedAt: number;
}

export type CompactionStrategy = "none" | "micro" | "rolling_summary";

export interface CompactionResult {
  compacted: boolean;
  strategy: CompactionStrategy;
  beforeTokens: number;
  afterTokens: number;
  droppedCount: number;
  messages: AgentMessage[];
  summary?: CompactionSummary;
}

const CJK_CHAR = /[\u4e00-\u9fff\u3400-\u4dbf\u3040-\u30ff\uac00-\ud7af]/;
const FILE_PATH_RE = /(?:^|[\s"'`(])([a-zA-Z0-9._-]+(?:\/[a-zA-Z0-9._-]+)+)/g;

/**
 * Fast, dependency-free token estimator calibrated for mixed CJK + English prompts.
 * ASCII ~ 4 chars/token, CJK ~ 1.5 chars/token (conservative ~0.68 tokens/char).
 */
export function estimateTokens(text: string): number {
  if (!text) return 0;
  let cjkCount = 0;
  for (let i = 0; i < text.length; i++) {
    if (CJK_CHAR.test(text[i]!)) cjkCount += 1;
  }
  const asciiCount = text.length - cjkCount;
  return Math.max(1, Math.ceil(asciiCount / 4 + cjkCount * 0.68));
}

export function estimateMessagesTokens(
  messages: Array<{ content: string | unknown[]; role?: string }>
): number {
  let total = 0;
  for (const m of messages) {
    if (typeof m.content === "string") {
      total += 4 + estimateTokens(m.content);
    } else if (Array.isArray(m.content)) {
      total += 4 + estimateTokens(JSON.stringify(m.content));
    } else {
      total += 4;
    }
  }
  return total;
}

function foldToolMessage(msg: AgentMessage): AgentMessage {
  const firstLine = (msg.content.split("\n")[0] ?? "").trim().slice(0, 120);
  return {
    ...msg,
    content: `[tool_result_folded name=${msg.toolName ?? "tool"} id=${msg.toolCallId ?? ""}] ${firstLine} (chars=${msg.content.length})`
  };
}

function summarizeBatch(
  batch: AgentMessage[],
  existing?: CompactionSummary
): CompactionSummary {
  const decisions = new Set<string>(existing?.decisions ?? []);
  const filesTouched = new Set<string>(existing?.filesTouched ?? []);
  const openIssues = new Set<string>(existing?.openIssues ?? []);
  let goal = existing?.goal ?? "";

  for (const msg of batch) {
    if (!goal && msg.role === "user" && msg.content.trim()) {
      goal = msg.content.trim().replace(/\s+/g, " ").slice(0, 160);
    }

    for (const match of msg.content.matchAll(FILE_PATH_RE)) {
      const p = match[1];
      if (p && p.length <= 120) filesTouched.add(p);
    }

    if (msg.role === "assistant") {
      const firstLine = msg.content.split("\n").find((l) => l.trim().length > 0)?.trim();
      if (firstLine && !firstLine.startsWith("Calling tool")) {
        decisions.add(firstLine.slice(0, 140));
      }
    }

    if (msg.role === "tool" && /ERROR:|failed|denied|Violation/i.test(msg.content)) {
      openIssues.add(`${msg.toolName ?? "tool"}: ${msg.content.slice(0, 120)}`);
    }
  }

  const last = batch[batch.length - 1];
  return {
    goal: goal || "Continue user task",
    decisions: Array.from(decisions).slice(-8),
    filesTouched: Array.from(filesTouched).slice(-12),
    openIssues: Array.from(openIssues).slice(-6),
    messageCount: (existing?.messageCount ?? 0) + batch.length,
    compactedUpToMessageId: last?.id ?? existing?.compactedUpToMessageId,
    updatedAt: Date.now()
  };
}

export function formatCompactionSummary(summary: CompactionSummary): string {
  const lines = [
    `<compaction_summary compacted_messages="${summary.messageCount}">`,
    `Goal: ${summary.goal}`
  ];
  if (summary.decisions.length > 0) {
    lines.push(`Decisions:\n${summary.decisions.map((d) => `- ${d}`).join("\n")}`);
  }
  if (summary.filesTouched.length > 0) {
    lines.push(`Files referenced: ${summary.filesTouched.join(", ")}`);
  }
  if (summary.openIssues.length > 0) {
    lines.push(`Open issues:\n${summary.openIssues.map((o) => `- ${o}`).join("\n")}`);
  }
  lines.push(`</compaction_summary>`);
  return lines.join("\n");
}

/**
 * 3-Stage progressive context compaction:
 * - Stage 2 (micro): when usage > 65% of available budget, fold older tool outputs.
 * - Stage 3 (rolling_summary): when usage > 80% of available budget, roll older turns into a structured summary.
 */
export function compactMessages(
  messages: AgentMessage[],
  options: {
    messageBudgetTokens: number;
    existingSummary?: CompactionSummary;
    keepRecentMessages?: number;
  }
): CompactionResult {
  const budget = Math.max(256, options.messageBudgetTokens);
  const keepRecent = Math.max(2, options.keepRecentMessages ?? 6);
  const beforeTokens = estimateMessagesTokens(messages);
  const ratio = beforeTokens / budget;

  if (ratio <= 0.65 || messages.length <= keepRecent) {
    return {
      compacted: false,
      strategy: "none",
      beforeTokens,
      afterTokens: beforeTokens,
      droppedCount: 0,
      messages,
      summary: options.existingSummary
    };
  }

  // Stage 2: Micro-compaction (fold older tool payloads while preserving recent steps intact)
  const cutoffIdx = Math.max(0, messages.length - keepRecent);
  const microMessages = messages.map((msg, idx) =>
    idx < cutoffIdx && msg.role === "tool" && msg.content.length > 160
      ? foldToolMessage(msg)
      : msg
  );
  const afterMicroTokens = estimateMessagesTokens(microMessages);

  if (afterMicroTokens / budget <= 0.80) {
    const changed = afterMicroTokens < beforeTokens;
    return {
      compacted: changed,
      strategy: changed ? "micro" : "none",
      beforeTokens,
      afterTokens: afterMicroTokens,
      droppedCount: 0,
      messages: microMessages,
      summary: options.existingSummary
    };
  }

  // Stage 3: Rolling summary — roll older messages into structured working summary
  let splitIdx = cutoffIdx;
  // Shrink recent window down to 2 if even tail exceeds budget
  while (
    splitIdx < microMessages.length - 2 &&
    estimateMessagesTokens(microMessages.slice(splitIdx)) > budget * 0.78
  ) {
    splitIdx += 1;
  }

  const archivedBatch = microMessages.slice(0, splitIdx);
  if (archivedBatch.length === 0) {
    return {
      compacted: afterMicroTokens < beforeTokens,
      strategy: afterMicroTokens < beforeTokens ? "micro" : "none",
      beforeTokens,
      afterTokens: afterMicroTokens,
      droppedCount: 0,
      messages: microMessages,
      summary: options.existingSummary
    };
  }

  const nextSummary = summarizeBatch(archivedBatch, options.existingSummary);
  const kept = microMessages.slice(splitIdx);
  const afterRollingTokens =
    estimateMessagesTokens(kept) + estimateTokens(formatCompactionSummary(nextSummary));

  return {
    compacted: true,
    strategy: "rolling_summary",
    beforeTokens,
    afterTokens: afterRollingTokens,
    droppedCount: archivedBatch.length,
    messages: kept,
    summary: nextSummary
  };
}
