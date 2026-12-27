import { toolCallRepository, approvalRepository, runRepository } from "../../database/repository";
import { toolSurface } from "../../events/surfaces";
import { imageLayoutForRequest, requestedImageSize } from "../../models/parameterResolver";
import { modelRouter } from "../../models/router";
import { policyEngine } from "../../policies/engine";
import { getKillAbortSignal, isKillSwitchEngaged } from "../../security";
import { effectiveRisk, canDispatchSkill } from "../../skills/runtime";
import { DELETE } from "../../skills/selfManagementIntent";
import { dispatchTool } from "../../tools/dispatcher";
import type { RunnerContext } from "../run/runner-context";
import type { ToolCallRequest } from "../run/state";
import { runStore } from "../run/store";
import { recordToolOutcome } from "./record-outcome";
import { deniedOutcome, dispatchOutcome } from "./tool-outcome";

/** Persist the request and enforce policy before dispatch. Return false to suspend the loop. */
export async function handleToolCall(
  runtime: RunnerContext,
  runId: string, toolCall: ToolCallRequest, advertised: boolean
): Promise<boolean> {
  const state = runStore.require(runId);
  runStore.incrementToolCalls(runId);

  toolCall.skillId = state.activeSkillId;

  const risk = effectiveRisk(state, toolCall);

  const trigger = state.messages.findLast(m =>
    m.runId === runId && (m.role === "assistant" || m.role === "user")
  );
  if (!trigger) throw new Error("A tool call requires a triggering message");
  const persistCall = () => toolCallRepository.addToolCall(
    toolCall.id,
    runId,
    trigger.id,
    toolCall.toolName,
    toolCall.input,
    risk,
    toolCall.skillId, state.skillActivationId
  );

  const decision = policyEngine.evaluate(
    toolCall.toolName,
    risk,
    state.privacyMode,
    { remote: state.remote }
  );

  const preview =
    toolCall.input && typeof toolCall.input === "object"
      ? toolCall.input
      : { value: toolCall.input };

  const blocked = isKillSwitchEngaged() ? deniedOutcome("kill_switch_engaged")
    : decision === "denied" ? deniedOutcome("tool_denied")
    : !advertised || !canDispatchSkill(state, toolCall) ? dispatchOutcome(toolCall, {
        ok: false, error: "Tool unavailable under current configuration or privacy policy."
      }) : undefined;
  const imageLayout = toolCall.toolName === "image.generate"
    ? imageLayoutForRequest(modelRouter.getActiveImageEndpoint(), toolCall.input,
        requestedImageSize(state.messages.findLast(m => m.role === "user")?.content ?? ""))
    : undefined;
  const summary = toolCall.toolName === DELETE
    ? "Zora 自管理 · " + (preview as {scope:string}).scope
    : (state.skill ? state.skill.metadata.name + " · " : "") + "Agent 计划执行工具 " + toolCall.toolName;
  const requestPayload = {
    message_id: trigger.id,
    tool_call_id: toolCall.id,
    tool_name: toolCall.toolName,
    risk,
    requires_approval: !blocked && decision === "requires_approval",
    skill_id: toolCall.skillId ?? null,
    ...(imageLayout && { image_layout: imageLayout }),
    preview
  };
  const emitArguments = async () => {
    await runtime.emit(state, "tool.args_delta", { tool_call_id: toolCall.id, delta: JSON.stringify(preview) });
    if (state.status !== "cancelled") await runtime.emit(state, "tool.arguments_completed", { tool_call_id: toolCall.id });
  };
  if (!blocked && decision === "requires_approval") {
    const approvalId = crypto.randomUUID();
    await runtime.emit(state, "tool.requested", requestPayload, "system", state.rootEventId, {
      persist: () => {
        persistCall();
        approvalRepository.addApproval(approvalId, runId, toolCall.id, summary, {
          toolName: toolCall.toolName, risk, ...preview
        });
        runRepository.updateRunStatus(runId, "waiting_for_approval");
      },
      apply: () => runStore.setWaitingForApproval(runId, approvalId, toolCall)
    });
    if (state.pendingApprovalId !== approvalId) return false;
    await emitArguments();
    if (state.pendingApprovalId !== approvalId) return false;
    await runtime.emit(state, "run.status_changed", { status: "waiting_for_approval" }, "system");
    if (state.pendingApprovalId !== approvalId) return false;
    await runtime.emit(
      state,
      "approval.requested",
      {
        approval_id: approvalId,
        tool_call_id: toolCall.id,
        risk,
        summary,
        details: preview
      },
      "system"
    );
    return false;
  }

  const signal = runtime.signalFor(runId);
  await runtime.emit(state, "tool.requested", requestPayload, "system", state.rootEventId, {
    persist: persistCall,
    apply: () => { if (!blocked) runStore.update(runId, { approvedToolCall: toolCall }); }
  });
  if (signal.aborted) return false;
  await emitArguments();
  if (signal.aborted) return false;
  if (blocked) await recordToolOutcome(runtime, state, toolCall, blocked);
  else await executeToolAndRecord(runtime, runId, toolCall);
  return true;
}

/** Recheck permissions, dispatch the tool and persist its outcome. */
export async function executeToolAndRecord(
  runtime: RunnerContext,
  runId: string,
  toolCall: ToolCallRequest
): Promise<void> {
  const state = runStore.require(runId);
  if (state.status !== "running") return;
  const runSig = runtime.signalFor(runId);
  state.executingToolCallId = toolCall.id;
  const toolStart = Date.now();
  const toolStartEvt = await runtime.emit(
    state,
    "tool.started",
    { tool_call_id: toolCall.id, tool_name: toolCall.toolName },
    "tool"
  );

  if (runSig.aborted || state.status !== "running") return;
  await runtime.emit(state, "activity.snapshot", toolSurface(toolCall.id, toolCall.toolName), "tool", toolStartEvt.event_id);
  if (runSig.aborted || state.status !== "running") return;
  runStore.update(runId, { approvedToolCall: undefined });

  if (isKillSwitchEngaged()) {
    await recordToolOutcome(runtime, state, toolCall, deniedOutcome("kill_switch_engaged"), toolStartEvt.event_id);
    return;
  }

  const risk = effectiveRisk(state, toolCall);
  const decision = policyEngine.evaluate(
    toolCall.toolName,
    risk,
    state.privacyMode,
    { remote: state.remote }
  );
  if (decision === "denied" || !canDispatchSkill(state, toolCall) ||
      (decision === "requires_approval" && !runtime.approved.has(toolCall))) {
    await recordToolOutcome(runtime, state, toolCall, deniedOutcome("tool_denied"), toolStartEvt.event_id);
    return;
  }

  // Persist 'running' before side-effectful dispatch so DB outcome failures never allow re-execution.
  toolCallRepository.markToolCallRunning(toolCall.id);

  const user = state.messages.findLast(m => m.role === "user");
  const direct = user && runtime.imageCalls.get(user) === toolCall.id;
  const dispatch = await dispatchTool(toolCall, {
    imageAttachments: direct ? user.attachments : undefined,
    allowLocalImages: !state.remote && !state.browser,
    exactImageSize: toolCall.toolName === "image.generate" ? requestedImageSize(user?.content ?? "") : undefined,
    timeoutMs: state.budgets.toolTimeoutMs,
    signal: AbortSignal.any([getKillAbortSignal(), runSig]),
    privacyMode: state.privacyMode
  });
  if (runStore.get(runId) !== state || runStore.get(runId)?.status === "cancelled") return;
  const toolDurationMs = Math.max(0, Date.now() - toolStart);

  await recordToolOutcome(
    runtime,
    state, toolCall, dispatchOutcome(toolCall, dispatch), toolStartEvt.event_id, toolDurationMs
  );
}
