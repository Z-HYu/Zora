import { t } from "../../i18n/locale";
import { eventRepository, messageRepository } from "../../database/repository";
import { logger } from "../../host/logger";
import { buildInferencePolicy } from "../../models/policy";
import { modelRouter } from "../../models/router";
import { detectInjection } from "../../security";
import { scopedRoute } from "../../skills/runtime";
import { SELF_MANAGEMENT } from "../../skills/selfManagementIntent";
import { executeToolAndRecord } from "../execution/tool-call";
import {
  isDirectImageRequest,
  executeDirectImage,
} from "../handlers/direct-image";
import { localReply } from "../handlers/local-reply";
import { executeManagement } from "../handlers/self-management";
import { classifyTask } from "../routing/classify-task";
import { bootstrapSkill } from "../routing/skill-bootstrap";
import { restoreModelRoute } from "../routing/task-router";
import { enterRunning } from "../run/lifecycle";
import type { RunnerContext } from "../run/runner-context";
import type { RunState } from "../run/state";
import { runStore } from "../run/store";

/** Start or resume the turn. Only model-backed turns return control to the inference loop. */
export async function prepareTurn(
  runtime: RunnerContext,
  state: RunState,
  onResumed?: () => void,
) {
  const runId = state.id;
  const resuming = state.status !== "pending";
  const openReply =
    state.status === "paused"
      ? eventRepository.getOpenAssistantReply(runId)
      : undefined;
  // A resumed execution can be running again before an earlier await returns.
  const signal = runtime.acquireSignal(runId);
  const running = () => !signal.aborted && state.status === "running";
  if (state.status === "pending") {
    state.traceId = crypto.randomUUID();
    const user = state.messages.findLast(
      (m) => m.role === "user" && m.runId === runId,
    );
    if (!user) throw new Error(t("agent.noInput"));
    if (
      state.skillSelection?.mode !== "explicit" &&
      isDirectImageRequest(user, state.input)
    ) {
      user.directImage = true;
    }
    const message = { message_id: user.id, role: "user" };
    const attachments = user.attachments?.length
      ? { attachments: user.attachments }
      : {};
    const metadata = {
      privacy_mode: state.privacyMode,
      ...(user.directImage && { direct_image: true }),
      ...(state.skillSelection && { skill_selection: state.skillSelection }),
      ...((state.remote || state.browser) && { remote: true }),
      ...attachments,
    };
    // Once the client can stop a started run, its submitted input must already be in history.
    const started = await enterRunning(runtime, state, () => {
      messageRepository.addMessage(user.id, runId, "user", {
        text: user.content,
        ...metadata,
      });
    });
    if (signal.aborted) return;
    await runtime.emit(
      state,
      "message.started",
      { ...message, ...metadata },
      "agent",
      started.event_id,
    );
    if (signal.aborted) return;
    await runtime.emit(
      state,
      "message.delta",
      { ...message, delta: user.content },
      "agent",
      started.event_id,
    );
    if (signal.aborted) return;
    await runtime.emit(
      state,
      "message.completed",
      { ...message, ...attachments },
      "agent",
      started.event_id,
    );
    state.rootEventId = started.event_id;
    if (!running()) return;
    await emitInjectionHints(runtime, runId);
  } else {
    await enterRunning(runtime, state, undefined, onResumed);
  }

  // Resume any tool call approved right before a pause without re-requesting approval.
  if (running() && state.approvedToolCall) {
    await executeToolAndRecord(runtime, runId, state.approvedToolCall);
  }
  if (!running()) return;
  const user = state.messages.findLast((m) => m.role === "user");
  if (user?.directImage) {
    await executeDirectImage(runtime, state, user);
    return;
  }
  let route = runtime.turnRoutes.get(state);
  if (!route && resuming) {
    route = restoreModelRoute(eventRepository.getTaskRoute(runId));
    if (route) runtime.turnRoutes.set(state, route);
  }
  if (!route) {
    const routeStart = Date.now();
    const routeStartEvt = await runtime.emit(
      state,
      "step.started",
      { step_name: "task_route", step_id: "route" },
      "system",
    );
    if (!running()) return;
    route = await classifyTask(runtime, state, routeStartEvt.event_id);
    if (!running()) return;
    const capability = modelRouter.getCapability(state.modelId);
    if (!(await bootstrapSkill(runtime, state, route, signal)) || !running())
      return;
    runtime.turnRoutes.set(state, route);
    const policy = buildInferencePolicy(scopedRoute(state, route), capability);
    const modelImage =
      route.reason === "image_direct" &&
      user &&
      !state.activeSkillId &&
      !route.localReply;
    const localExecution =
      modelImage || route.localReply || state.activeSkillId === SELF_MANAGEMENT;
    await runtime.emit(
      state,
      "step.finished",
      {
        step_name: "task_route",
        step_id: "route",
        complexity: route.complexity,
        intent: policy.intent,
        tool_mode: policy.toolMode,
        tool_names: policy.toolNames,
        source: route.source,
        reason: route.reason,
        classifier: route.classifier,
        skill_id: state.activeSkillId,
        route_model_calls: route.classifier ? 1 : 0,
        execution_mode: localExecution
          ? route.classifier
            ? "hybrid"
            : "local"
          : "model",
        ...(!localExecution && {
          thinking: policy.thinking,
          prompt_suppress_thinking: policy.promptSuppressThinking,
        }),
        duration_ms: Math.max(0, Date.now() - routeStart),
      },
      "system",
      routeStartEvt.event_id,
      modelImage
        ? {
            persist: () => messageRepository.markDirectImage(user.id, runId),
            apply: () => {
              user.directImage = true;
            },
          }
        : undefined,
    );
    logger.info("runner", `route run=${runId} -> ${route.complexity}`, {
      source: route.source,
      reason: route.reason,
    });
  }

  if (!running()) return;
  if (route.localReply) return localReply(runtime, state, route.localReply);
  if (user?.directImage) {
    await executeDirectImage(runtime, state, user);
    return;
  }
  if (
    route.reason === "self_management" &&
    state.activeSkillId !== SELF_MANAGEMENT
  ) {
    await localReply(runtime, state, t("agent.managementOff"));
    return;
  }
  if (state.activeSkillId === SELF_MANAGEMENT) {
    await executeManagement(runtime, state, route);
    return;
  }
  return { running, signal, route, openReply };
}

async function emitInjectionHints(
  runtime: RunnerContext,
  runId: string,
): Promise<void> {
  const state = runStore.require(runId);
  const userText =
    state.messages.filter((m) => m.role === "user").at(-1)?.content ??
    state.input.find(
      (p): p is { type: "text"; text: string } => p.type === "text",
    )?.text ??
    "";
  const hints = detectInjection(userText);
  if (hints.length === 0) return;
  await runtime.emit(
    state,
    "security.injection_hint",
    { matches: hints },
    "system",
  );
}
