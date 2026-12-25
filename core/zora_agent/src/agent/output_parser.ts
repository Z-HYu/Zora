import type { ModelStreamEvent } from "../models/types";
import type { AgentModelResult, ToolCallRequest } from "./state";

export interface CollectOptions {
  runId: string;
  messageId?: string;
  skillId?: string;
  onDelta?: (messageId: string, delta: string) => void | Promise<void>;
  /** Called for model-provided reasoning summary chunks. */
  onReasoningDelta?: (delta: string) => void | Promise<void>;
}

const TOOL_OPEN = "<<<tool_call>>>";
const TOOL_BLOCK_RE = /^<<<tool_call>>>\s*([\s\S]*?)\s*<<<end>>>/i;

// Hold only a possible delimiter between chunks. A complete tool envelope is
// parsed at end of stream, never sent as assistant Markdown.
function visibleTextEnd(text: string, from: number): number {
  for (let i = text.indexOf("<", from); i >= 0; i = text.indexOf("<", i + 1)) {
    const token = text.slice(i, i + TOOL_OPEN.length).toLowerCase();
    if (!TOOL_OPEN.startsWith(token)) continue;
    if (token.length < TOOL_OPEN.length) return i;
    // Quoted examples in Markdown are data, not actions.
    const prefix = text.slice(0, i);
    const fences = prefix.match(/^[ \t]*(?:```|~~~)/gm);
    if (fences && fences.length % 2 !== 0) continue;
    const inline = prefix.slice(prefix.lastIndexOf("\n") + 1).match(/`+/g);
    if (!inline || inline.length % 2 === 0) return i;
  }
  return text.length;
}

/**
 * Collect a model stream into a single AgentModelResult.
 * Prefers structured toolCall events; falls back to text markers; else final text.
 */
export async function collectModelResult(
  stream: AsyncIterable<ModelStreamEvent>,
  options: CollectOptions
): Promise<AgentModelResult> {
  const messageId = options.messageId ?? crypto.randomUUID();
  let text = "";
  let sent = 0;
  let inToolBlock = false;
  let structuredTool: { name: string; arguments: unknown; id?: string } | undefined;

  for await (const chunk of stream) {
    if (chunk.error) {
      throw new Error(chunk.error);
    }
    if (chunk.toolCall) {
      structuredTool = chunk.toolCall;
    }
    if (chunk.reasoning) {
      await options.onReasoningDelta?.(chunk.reasoning);
    }
    if (chunk.text) {
      text += chunk.text;
      if (!inToolBlock) {
        const end = visibleTextEnd(text, sent);
        if (end > sent) await options.onDelta?.(messageId, text.slice(sent, end));
        sent = end;
        inToolBlock = text.length - sent >= TOOL_OPEN.length;
      }
    }
  }

  if (structuredTool) {
    const toolCall: ToolCallRequest = {
      id: crypto.randomUUID(),
      runId: options.runId,
      toolName: structuredTool.name,
      input: structuredTool.arguments ?? {},
      skillId: options.skillId,
      createdAt: Date.now()
    };
    return { type: "tool_call", text: text.slice(0, sent), toolCall };
  }

  const match = inToolBlock ? text.slice(sent).match(TOOL_BLOCK_RE) : null;
  if (match?.[1]) {
    try {
      const parsed = JSON.parse(match[1].trim()) as {
        name?: string;
        tool?: string;
        input?: unknown;
        arguments?: unknown;
      };
      const name = parsed.name ?? parsed.tool;
      if (name) {
        const toolCall: ToolCallRequest = {
          id: crypto.randomUUID(),
          runId: options.runId,
          toolName: name,
          input: parsed.input ?? parsed.arguments ?? {},
          skillId: options.skillId,
          createdAt: Date.now()
        };
        return { type: "tool_call", text: text.slice(0, sent), toolCall };
      }
    } catch {
      // fall through to final
    }
  }

  // Preserve literal '<', incomplete markers and ordinary non-protocol text.
  if (sent < text.length) await options.onDelta?.(messageId, text.slice(sent));
  return { type: "final", messageId, text };
}
