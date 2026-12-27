import type { PrivacyMode } from "../events/protocol";
import { toolRegistry } from "./registry";
import type { ToolCallRequest } from "../agent/run/state";

export interface DispatchOptions {
  exactImageSize?: string;
  imageAttachments?: readonly import("../agent/run/state").MessageAttachment[];
  allowLocalImages?: boolean;
  timeoutMs: number;
  signal?: AbortSignal;
  privacyMode?: PrivacyMode;
}

export interface DispatchResult {
  ok: boolean;
  result?: unknown;
  error?: string;
  timedOut?: boolean;
}

/**
 * Run the tool with a combined abort (caller kill-switch + per-run cancel + timeout).
 * Waits until execute returns after cancel so subprocesses/fetches terminate cleanly
 * before the dispatcher reports aborted/timed out.
 */
export async function dispatchTool(
  toolCall: ToolCallRequest,
  options: DispatchOptions
): Promise<DispatchResult> {
  const tool = toolRegistry.getTool(toolCall.toolName);
  if (!tool) {
    return { ok: false, error: `Tool not found: ${toolCall.toolName}` };
  }

  if (options.signal?.aborted) {
    return { ok: false, error: "Tool aborted" };
  }

  const timeoutMs = tool.timeoutMs ?? options.timeoutMs;
  const combined = new AbortController();
  let timedOut = false;
  const onParentAbort = () => combined.abort();
  options.signal?.addEventListener("abort", onParentAbort, { once: true });
  const timer = setTimeout(() => {
    timedOut = true;
    combined.abort();
  }, timeoutMs);

  try {
    const result = await tool.execute(toolCall.input, combined.signal, {
      exactImageSize: options.exactImageSize,
      imageAttachments: options.imageAttachments,
      allowLocalImages: options.allowLocalImages,
      runId: toolCall.runId,
      toolCallId: toolCall.id,
      privacyMode: options.privacyMode ?? "local_only",
      signal: combined.signal
    });
    if (combined.signal.aborted) {
      return {
        ok: false,
        error: timedOut
          ? `Tool timed out after ${timeoutMs}ms`
          : "Tool aborted",
        timedOut
      };
    }
    return { ok: true, result };
  } catch (err: unknown) {
    const e = err as { message?: string; aborted?: boolean };
    if (combined.signal.aborted || e.aborted) {
      return {
        ok: false,
        error: timedOut
          ? `Tool timed out after ${timeoutMs}ms`
          : (e.message ?? "Tool aborted"),
        timedOut
      };
    }
    return {
      ok: false,
      error: e.message ?? "Tool execution failed"
    };
  } finally {
    clearTimeout(timer);
    options.signal?.removeEventListener("abort", onParentAbort);
  }
}
