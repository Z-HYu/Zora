import { t } from "../../i18n/locale";
import { messageRepository, toolCallRepository } from "../../database/repository";
import { toolUpdate } from "../../events/surfaces";
import { logger } from "../../host/logger";
import { failRun } from "../run/lifecycle";
import type { RunnerContext } from "../run/runner-context";
import type { RunState, ToolCallRequest } from "../run/state";
import { runStore } from "../run/store";
import type { ToolOutcome } from "./tool-outcome";

/** Commit the tool message and observation with the terminal tool event. */
export async function recordToolOutcome(
  runtime: RunnerContext,
  state: RunState,
  call: ToolCallRequest,
  outcome: ToolOutcome,
  parentEventId?: string,
  durationMs?: number
): Promise<void> {
  const { status, summary, result, reason, userDenied } = outcome;
  if (parentEventId) {
    await runtime.emit(state, "activity.delta", toolUpdate(call.id, status), "tool", parentEventId);
    if (state.status === "cancelled") return;
  }
  const kind = status === "completed" ? "tool_result" : status === "failed"
    ? "tool_failed" : userDenied ? "user_denied" : "tool_denied";
  const metadata = { toolCallId: call.id, toolName: call.toolName, createdAt: Date.now() };
  const fields = { tool_call_id: call.id, tool_name: call.toolName };
  const messageId = crypto.randomUUID();

  try {
    await runtime.emit(
      state,
      `tool.${status}`,
      { ...fields, message_id: messageId, duration_ms: durationMs, result, reason },
      userDenied ? "system" : "tool",
      parentEventId,
      {
        persist: () => {
          toolCallRepository.completeToolCall(call.id, result, status);
          messageRepository.addMessage(messageId, state.id, "tool", {
            ...fields,
            text: summary,
            result, duration_ms: durationMs, reason,
            tool_status: status
          });
        },
        apply: () => {
          state.executingToolCallIds?.delete(call.id);
          runStore.removePendingCall(state.id, call.id);
          runStore.addObservation(state.id, {
            ...metadata,
            id: crypto.randomUUID(),
            kind,
            summary,
            data: outcome.observationData ?? result
          });
          runStore.addMessage(state.id, {
            ...metadata,
            id: messageId,
            role: "tool",
            content: summary,
            toolStatus: status
          });
        }
      }
    );
  } catch (err) {
    const msg = err instanceof Error ? err.message : String(err);
    logger.error("runner", "Failed to persist tool outcome", {
      runId: state.id,
      toolCallId: call.id,
      error: msg
    });
    await failRun(runtime, state.id, t("tool.persist", msg));
  }
}
