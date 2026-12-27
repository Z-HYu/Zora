import { auditRepository } from "../../database/repository";
import { buildInferencePolicy } from "../../models/policy";
import { modelRouter } from "../../models/router";
import { skillRegistry } from "../../skills/registry";
import { scopedRoute } from "../../skills/runtime";
import { assembleContextWithTelemetry } from "../context/context-assembly";
import { handleToolCall } from "../execution/tool-call";
import { streamAssistant } from "../inference/stream-assistant";
import { completeRun, failRun } from "../run/lifecycle";
import type { RunnerContext } from "../run/runner-context";
import type { RunState } from "../run/state";
import { runStore } from "../run/store";
import { checkBudgets } from "./budgets";
import { prepareTurn } from "./prepare-turn";

/** Run model steps until a final reply, suspension, cancellation or failure. */
export async function agentLoop(
  runtime: RunnerContext,
  state: RunState,
  onResumed?: () => void
): Promise<void> {
  const turn = await prepareTurn(runtime, state, onResumed);
  if (!turn) return;
  const { running, signal, route } = turn;
  let { openReply } = turn;
  const runId = state.id;

  // A direct answer is one iteration of the same loop, with no callable tools.
  while (running()) {
    const budget = checkBudgets(state);
    if (!budget.ok) {
      await failRun(runtime, runId, budget.reason ?? "Budget exceeded");
      return;
    }

    runStore.incrementSteps(runId);

    const backend = modelRouter.getBackend(state.modelId);
    const allowed = modelRouter.validatePrivacyPolicy(backend, state.privacyMode);
    if (!allowed) {
      const err = `Security Policy Violation: Cloud model "${backend.name}" is blocked under LocalOnly mode.`;
      auditRepository.addAuditEvent(runId, "system", "policy.violation", {
        backend_id: backend.id,
        backend_name: backend.name,
        privacy_mode: state.privacyMode
      });
      await failRun(runtime, runId, err);
      return;
    }

    const policy = buildInferencePolicy(scopedRoute(state, route), modelRouter.getCapability(state.modelId));
    if (state.skill && !skillRegistry.valid(state.skill)) {
      await failRun(runtime, runId, "技能已停用或文件校验失败");
      return;
    }
    const context = await assembleContextWithTelemetry(runtime, state, policy, backend, signal, openReply?.text);
    if (!context || !running()) return;
    runStore.incrementModelCalls(runId);

    const modelResult = await streamAssistant(runtime, runId, context, policy, backend, openReply);
    // A later model call after tool execution owns a separate message.
    openReply = undefined;
    if (modelResult.kind === "failed" || !running()) return;
    if (modelResult.kind === "paused") return;

    if (modelResult.kind === "final") {
      await completeRun(runtime, runId, modelResult.text);
      return;
    }

    if (modelResult.kind === "tool_call") {
      const advertised = context.tools.some((tool) => tool.name === modelResult.toolCall.toolName);
      const shouldContinue = await handleToolCall(runtime, runId, modelResult.toolCall, advertised);
      if (!shouldContinue) return;
      continue;
    }
  }
}
