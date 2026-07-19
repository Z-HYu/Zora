import type { ModelStreamEvent } from "../models/types";
import { newId, type AgentModelResult, type ToolCallRequest } from "./state";

export interface CollectOptions {
  runId: string;
  messageId?: string;
  skillId?: string;
  onDelta?: (messageId: string, delta: string) => void | Promise<void>;
  /** Called for model-provided reasoning summary chunks. */
  onReasoningDelta?: (delta: string) => void | Promise<void>;
}

const TOOL_BLOCK_RE =
  /<<<tool_call>>>\s*([\s\S]*?)\s*<<<end>>>/i;

/**
 * Collect a model stream into a single AgentModelResult.
 * Prefers structured toolCall events; falls back to text markers; else final text.
 */
export async function collectModelResult(
  stream: AsyncIterable<ModelStreamEvent>,
  options: CollectOptions
): Promise<AgentModelResult> {
  const messageId = options.messageId ?? newId("msg");
  let text = "";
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
      await options.onDelta?.(messageId, chunk.text);
    }
  }

  if (structuredTool) {
    const toolCall: ToolCallRequest = {
      id: structuredTool.id ?? newId("tool"),
      runId: options.runId,
      toolName: structuredTool.name,
      input: structuredTool.arguments ?? {},
      skillId: options.skillId,
      createdAt: Date.now()
    };
    return { type: "tool_call", toolCall };
  }

  const match = text.match(TOOL_BLOCK_RE);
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
          id: newId("tool"),
          runId: options.runId,
          toolName: name,
          input: parsed.input ?? parsed.arguments ?? {},
          skillId: options.skillId,
          createdAt: Date.now()
        };
        return { type: "tool_call", toolCall };
      }
    } catch {
      // fall through to final
    }
  }

  return { type: "final", messageId, text: text.trim() };
}
