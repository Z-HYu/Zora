import { toolRegistry } from "./registry";
import type { ToolCallRequest } from "../agent/state";

export interface DispatchOptions {
  timeoutMs: number;
  signal?: AbortSignal;
}

export interface DispatchResult {
  ok: boolean;
  result?: unknown;
  error?: string;
  timedOut?: boolean;
}

export async function dispatchTool(
  toolCall: ToolCallRequest,
  options: DispatchOptions
): Promise<DispatchResult> {
  const tool = toolRegistry.getTool(toolCall.toolName);
  if (!tool) {
    return { ok: false, error: `Tool not found: ${toolCall.toolName}` };
  }

  const timeoutMs = options.timeoutMs;
  let timer: ReturnType<typeof setTimeout> | undefined;

  try {
    const result = await Promise.race([
      tool.execute(toolCall.input),
      new Promise<never>((_, reject) => {
        timer = setTimeout(() => {
          reject(Object.assign(new Error(`Tool timed out after ${timeoutMs}ms`), { timedOut: true }));
        }, timeoutMs);
        options.signal?.addEventListener("abort", () => {
          reject(Object.assign(new Error("Tool aborted"), { aborted: true }));
        });
      })
    ]);
    return { ok: true, result };
  } catch (err: unknown) {
    const e = err as { message?: string; timedOut?: boolean };
    return {
      ok: false,
      error: e.message ?? "Tool execution failed",
      timedOut: Boolean(e.timedOut)
    };
  } finally {
    if (timer) clearTimeout(timer);
  }
}
