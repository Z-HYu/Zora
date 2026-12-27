import {
  messageRepository,
  toolCallRepository,
  approvalRepository,
  runRepository
} from "../../database/repository";
import { type RunnerContext, InvalidRunCommand } from "../run/runner-context";
import { runStore } from "../run/store";
import { deniedOutcome } from "./tool-outcome";

/** Calls onResolved once after committing the decision, before any continued execution. */
export async function resolveApproval(
  runtime: RunnerContext,
  continueRun: (runId: string) => Promise<void>,
  approvalId: string, decision: "approved" | "denied", onResolved?: () => void
): Promise<void> {
  const state = runStore.findByApprovalId(approvalId);
  if (!state || state.status !== "waiting_for_approval") {
    throw new InvalidRunCommand(`No active run found for approval_id: ${approvalId}`);
  }
  const runId = state.id;
  const signal = runtime.signalFor(runId);
  const toolCall = state.pendingToolCall;
  if (!toolCall) {
    throw new InvalidRunCommand(`No pending tool call for approval ${approvalId}`);
  }

  if (decision === "denied") {
    const denied = deniedOutcome("User denied execution permission.", true);
    const deniedMsgId = crypto.randomUUID();
    const now = Date.now();
    await runtime.emit(
      state,
      "approval.resolved",
      { approval_id: approvalId, tool_call_id: toolCall.id, decision },
      "system",
      state.rootEventId,
      {
        persist: () => {
          approvalRepository.resolveApproval(approvalId, "denied");
          toolCallRepository.completeToolCall(toolCall.id, denied.result, "denied");
          messageRepository.addMessage(deniedMsgId, runId, "tool", {
            tool_call_id: toolCall.id,
            tool_name: toolCall.toolName,
            text: denied.summary, result: denied.result, reason: denied.reason,
            tool_status: "denied"
          });
          runRepository.updateRunStatus(runId, "running");
        },
        apply: () => {
          runStore.addObservation(runId, {
            id: crypto.randomUUID(),
            kind: "user_denied",
            toolCallId: toolCall.id,
            toolName: toolCall.toolName,
            summary: denied.summary,
            data: denied.result,
            createdAt: now
          });
          runStore.addMessage(runId, {
            id: deniedMsgId,
            role: "tool",
            toolCallId: toolCall.id,
            toolName: toolCall.toolName,
            content: denied.summary,
            toolStatus: "denied",
            createdAt: now
          });
          runStore.update(runId, {
            status: "running",
            skillDenied: !!state.skill,
            pendingApprovalId: undefined,
            pendingToolCall: undefined,
            approvedToolCall: undefined
          });
          onResolved?.();
        }
      }
    );

    if (runStore.get(runId) !== state || runStore.get(runId)?.status === "cancelled") return;
    await runtime.emit(
      state,
      "tool.denied",
      {
        message_id: deniedMsgId,
        tool_call_id: toolCall.id,
        tool_name: toolCall.toolName,
        result: denied.result,
        reason: denied.reason
      },
      "system"
    );

    if (signal.aborted || runStore.get(runId)?.status !== "running") return;
    await continueRun(runId);
    return;
  }

  await runtime.emit(
    state,
    "approval.resolved",
    { approval_id: approvalId, tool_call_id: toolCall.id, decision },
    "system",
    state.rootEventId,
    {
      persist: () => {
        approvalRepository.resolveApproval(approvalId, "approved");
        runRepository.updateRunStatus(runId, "running");
      },
      apply: () => {
        runtime.approved.add(toolCall);
        runStore.update(runId, {
          status: "running",
          pendingApprovalId: undefined,
          pendingToolCall: undefined,
          approvedToolCall: toolCall
        });
        onResolved?.();
      }
    }
  );

  // If paused or cancelled during approval.resolved callback, preserve approvedToolCall for resume.
  if (signal.aborted || runStore.get(runId)?.status !== "running") return;
  await continueRun(runId);
}
