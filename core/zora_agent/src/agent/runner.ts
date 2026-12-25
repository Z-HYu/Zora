import { directImageInput, isDirectImageRequest } from "./directImage";
import { ManagementTurn } from "../tools/selfManagement";
import { DELETE, SELF_MANAGEMENT, managementHelp, managementRequest } from "../skills/selfManagementIntent";
import { effectiveRisk, scopedRoute, canDispatchSkill } from "../skills/runtime";
import { SkillError } from "../skills/pack";
import { estimateTokens } from "./compactor";
import { deniedOutcome, dispatchOutcome, type ToolOutcome } from "./toolOutcome";
import { sqlite } from "../database/db";
import {
  auditRepository,
  messageRepository,
  toolCallRepository,
  approvalRepository,
  skillRepository,
  runRepository,
  runSummaryRepository
} from "../database/repository";
import { modelRouter, validateEndpointPrivacy } from "../models/router";
import { planHybridRoute, type RoutingPlan } from "./hybridRouter";
import { policyEngine } from "../policies/engine";
import { skillMatcher } from "../skills/matcher";
import { skillRegistry } from "../skills/registry";
import { dispatchTool } from "../tools/dispatcher";
import { imageLayoutForRequest, requestedImageSize } from "../models/parameterResolver";
import { modelParameterTrace } from "../models/parameterTrace";
import {
  detectInjection,
  getKillAbortSignal,
  isKillSwitchEngaged
} from "../security";
import { memoryStore } from "../memory/store";
import { logger } from "../host/logger";
import { checkBudgets } from "./budgets";
import { isLlmCompactionEnabled, summarizeBatchWithLlm } from "./llmCompactor";
import {
  ContextBudgetExceededError,
  contextBuilder,
  type ModelContext
} from "./context";
import type { ModelBackend, ModelMessage } from "../models/types";
import type { ZoraEvent, ZoraEventType } from "../events/protocol";
import type { EventBus, EventTransition } from "./events";
import { collectModelResult } from "./output_parser";
import { buildInferencePolicy, permitsTool, type InferencePolicy } from "../models/policy";
import {
  classifyFromMessages,
  type RouteResult
} from "./task_router";
import { runStore, type CreateRunInput } from "./store";
import {
  newId,
  type AgentMessage,
  type RunState,
  type ToolCallRequest
} from "./state";

export interface RunnerOptions {
  onHistoryRemoved?: (ids: string[]) => void;
  events: EventBus;
  /** Artificial pacing between events for UI (ms). 0 in tests. */
  eventDelayMs?: number;
  /** Optional explicit switch for LLM rolling semantic compaction (default: off unless env/run enables). */
  enableLlmCompaction?: boolean;
}

class RunPausedError extends Error {}

export class AgentRunner {
  private readonly imageCalls = new WeakMap<AgentMessage, string>();
  private readonly managementTurns = new WeakMap<RunState, { traceId: string; turn: ManagementTurn }>();
  private readonly approved = new WeakSet<ToolCallRequest>();
  private eventDelayMs: number;
  private runAborts = new Map<string, AbortController>();
  // RunState survives follow-up messages. traceId identifies just the current turn.
  private readonly turnRoutes = new WeakMap<RunState, { traceId?: string; route: RouteResult }>();

  constructor(private options: RunnerOptions) {
    this.eventDelayMs = options.eventDelayMs ?? 0;
  }

  private get events(): EventBus {
    return this.options.events;
  }

  private async emit(
    state: RunState,
    type: ZoraEventType,
    payload: unknown,
    source: "agent" | "system" | "tool" | "model" = "agent",
    parentEventId?: string,
    transition?: EventTransition
  ): Promise<ZoraEvent> {
    const latest = runStore.get(state.id) ?? state;
    const evt = await this.events.publish(type, payload, {
      runId: latest.id,
      threadId: latest.threadId,
      source,
      transition,
      traceId: latest.traceId,
      parentEventId:
        type === "run.started" ? undefined : (parentEventId ?? latest.rootEventId)
    });
    if (this.eventDelayMs > 0) {
      await new Promise((r) => setTimeout(r, this.eventDelayMs));
    }
    return evt;
  }

  createRun(input: CreateRunInput): RunState {
    const prior = input.runId && runStore.get(input.runId);
    if (prior && prior.skillActivationId) {
      // Do not let a second turn reuse a still-running skill's mutable state.
      if (prior.status === "running") throw new Error("当前技能仍在执行，请先停止或等待完成");
      this.cancelRun(prior.id);
    }
    return runStore.create(input);
  }

  getRun(runId: string): RunState | undefined {
    return runStore.get(runId);
  }

  cancelRun(runId: string): RunState {
    this.runAborts.get(runId)?.abort();
    this.runAborts.delete(runId);
    const existing = runStore.require(runId);
    sqlite.transaction(() => {
      if (existing.pendingApprovalId) {
        approvalRepository.resolveApproval(existing.pendingApprovalId, "cancelled");
      }
      if (existing.pendingToolCall) {
        toolCallRepository.completeToolCall(
          existing.pendingToolCall.id,
          { error: "Run cancelled." },
          "cancelled"
        );
      }
      if (existing.approvedToolCall) {
        toolCallRepository.completeToolCall(
          existing.approvedToolCall.id,
          { error: "Run cancelled." },
          "cancelled"
        );
      }
      runRepository.updateRunStatus(runId, "cancelled");
    })();
    void this.completeSkill(existing, "cancelled");
    return runStore.update(runId, {
      status: "cancelled",
      pendingApprovalId: undefined,
      pendingToolCall: undefined,
      approvedToolCall: undefined
    });
  }

  pauseRun(runId: string): RunState {
    const state = runStore.require(runId);
    if (state.status !== "running") {
      throw new Error(`Only a running session can be paused (current: ${state.status})`);
    }
    return runStore.setStatus(runId, "paused");
  }

  async resumeRun(runId: string): Promise<RunState> {
    const state = runStore.require(runId);
    if (state.status !== "paused") {
      throw new Error(`Only a paused session can be resumed (current: ${state.status})`);
    }
    await this.executeRun(runId);
    return runStore.require(runId);
  }

  setRunModel(runId: string, modelId: string): RunState {
    if (!modelRouter.hasBackend(modelId)) {
      throw new Error(`Model ${modelId} was not found`);
    }
    return runStore.setModelId(runId, modelId);
  }

  /** Cancel in-memory run (if any) and remove from store + DB. */
  deleteRun(runId: string): boolean {
    try {
      const existing = runStore.get(runId);
      if (existing && existing.status === "running") {
        runStore.setStatus(runId, "cancelled");
      }
    } catch {
      // ignore
    }
    const active = runStore.get(runId);
    if (active?.skillActivationId) this.cancelRun(runId);
    this.events.clearSeq(runId);
    runStore.delete(runId);
    return runRepository.deleteRun(runId);
  }

  async startRun(runId: string): Promise<void> {
    let state = runStore.require(runId);
    if (!state.traceId) {
      state = runStore.update(runId, { traceId: newId("tr") });
    }
    await this.emitInjectionHints(runId);
    await this.executeRun(runId);
  }

  private async emitInjectionHints(runId: string): Promise<void> {
    const state = runStore.require(runId);
    const userText =
      state.messages.filter((m) => m.role === "user").at(-1)?.content ??
      state.input.find((p): p is { type: "text"; text: string } => p.type === "text")?.text ??
      "";
    const hints = detectInjection(userText);
    if (hints.length === 0) return;
    await this.emit(
      state,
      "security.injection_hint",
      { matches: hints },
      "system"
    );
  }

  private async bootstrapSkill(state: RunState, route: RouteResult): Promise<boolean> {
    const selection = state.skillSelection ?? { mode: "auto" };
    if (route.localReply || selection.mode === "off" || state.skillActivationId) return true;
    const text = state.messages.findLast(m => m.role === "user")?.content ?? "";
    const preview = skillMatcher.preview(text, route.intent);
    const proposed = route.skillId && selection.mode === "auto" ? skillRegistry.getSkill(route.skillId) : undefined;
    if (route.skillId && selection.mode === "auto" &&
        (!proposed?.enabled || !proposed.auto || proposed.issue ||
          (route.skillId === SELF_MANAGEMENT && proposed.source !== "builtin"))) {
      route.toolNames = [];
      route.localReply = "匹配的技能已停用或发生变化，请重新选择。";
      return true;
    }
    const match = selection.mode === "explicit"
      ? { skillId: selection.id, reason: "手动选择", score: 1 }
      : proposed ? { skillId: proposed.metadata.id, reason: "模型语义匹配", score: 1 } : preview.match;
    if (!match) {
      if (preview.candidates.length) {
        await this.emit(state, "skill.matched", {
          candidates: preview.candidates.map(c => c.skillId), reason: "多个技能匹配，请手动选择"
        }, "system");
        // An ambiguous match must not fall through into an unrestricted action.
        route.toolNames = [];
      }
      return true;
    }
    const id = match.skillId;
    const activationId = newId("sk_act");
    const base = { skill_id: id, activation_id: activationId, selection: selection.mode,
      reason: match.reason, match_score: Math.round(match.score * 100) };
    await this.emit(state, "skill.matched", base, "system");
    if (state.status !== "running") return false;
    try {
      const pack = skillRegistry.load(id);
      const window = state.contextWindow ?? modelRouter.getContextWindow(state.modelId);
      if (estimateTokens(pack.instructions) > window / 2) throw new SkillError("TOO_LARGE", "技能正文过长，请精简后重试");
      const details = { ...base, skill_name: pack.metadata.name, version: pack.metadata.version, digest: pack.digest };
      await this.emit(state, "skill.loaded", details, "system");
      if (state.status !== "running") return false;
      if (!skillRegistry.valid(pack)) throw new SkillError("STALE","技能已变化，请重试");
      await this.emit(state, "skill.activated", details, "system", state.rootEventId, {
        persist: () => skillRepository.addSkillActivation(activationId, id, state.id, base.match_score, match.reason,
          { traceId: state.traceId, digest: pack.digest, version: pack.metadata.version, selection: selection.mode }),
        apply: () => {
          runStore.update(state.id, { activeSkillId: id, skillActivationId: activationId, skill: pack });
          skillRegistry.pin(pack, () => {
            if (state.skillActivationId !== activationId) return;
            const approval = state.pendingApprovalId;
            this.cancelRun(state.id);
            if (approval) void this.emit(state, "approval.resolved", { approval_id: approval, decision: "cancelled" }, "system");
            void this.emit(state, "run.cancelled", { status: "cancelled", reason: "技能已停用，已发生的操作不会自动撤销" }, "system");
          });
        }
      });
      return true;
    } catch (e) {
      const error = e instanceof SkillError ? e.message : "技能加载失败，请检查文件并重新导入";
      await this.emit(state, "skill.validation_failed", { ...base, error }, "system");
      await this.failRun(state.id, error);
      return false;
    }
  }

  async executeRun(runId: string): Promise<void> {
    let state = runStore.require(runId);

    if (state.status === "cancelled") {
      this.runAborts.delete(runId);
      await this.emit(state, "run.cancelled", { status: "cancelled" }, "system");
      return;
    }

    if (!this.runAborts.has(runId)) {
      this.runAborts.set(runId, new AbortController());
    }

    const wasPending = state.status === "pending";
    runStore.setStatus(runId, "running");
    state = runStore.require(runId);

    if (wasPending || !state.rootEventId) {
      if (!state.traceId) {
        state = runStore.update(runId, { traceId: newId("tr") });
      }
      const startedEvt = await this.emit(
        state,
        "run.started",
        { status: "running" },
        "system"
      );
      state = runStore.update(runId, { rootEventId: startedEvt.event_id });
      // Replay latest user message into timeline if needed
      const lastUser = [...state.messages].reverse().find((m) => m.role === "user");
      if (lastUser) {
        if (state.skillSelection?.mode !== "explicit" && isDirectImageRequest(lastUser, state.input)) {
          lastUser.directImage = true;
        }
        const attachmentPayload =
          lastUser.attachments && lastUser.attachments.length > 0
            ? { attachments: lastUser.attachments }
            : {};
        await this.emit(state, "message.started", {
          message_id: lastUser.id,
          role: "user",
          privacy_mode: state.privacyMode,
          ...(lastUser.directImage && { direct_image: true }),
          ...(state.skillSelection && { skill_selection: state.skillSelection }),
          ...((state.remote || state.browser) && { remote: true }),
          ...attachmentPayload
        });
        await this.emit(state, "message.delta", {
          message_id: lastUser.id,
          role: "user",
          delta: lastUser.content
        });
        await this.emit(state, "message.completed", {
          message_id: lastUser.id,
          role: "user",
          ...attachmentPayload
        });
        messageRepository.addMessage(lastUser.id, runId, "user", {
          text: lastUser.content,
          ...(lastUser.directImage && { direct_image: true }),
          ...attachmentPayload
        });
      }
    } else {
      await this.emit(state, "run.status_changed", { status: "running" }, "system");
    }

    // Resume any tool call approved right before a pause without re-requesting approval.
    state = runStore.require(runId);
    if (state.approvedToolCall && state.status === "running") {
      const approvedCall = state.approvedToolCall;
      runStore.update(runId, { approvedToolCall: undefined });
      await this.executeToolAndRecord(runId, approvedCall);
      state = runStore.require(runId);
      if (state.status === "cancelled") {
        await this.emit(state, "run.cancelled", { status: "cancelled" }, "system");
        return;
      }
      if (state.status !== "running") return;
    }

    state = runStore.require(runId);
    if (state.status !== "running") return;
    const user = state.messages.findLast(m => m.role === "user");
    if (user?.directImage) {
      await this.executeDirectImage(state, user);
      return;
    }
    const prior = this.turnRoutes.get(state);
    let route = prior && prior.traceId === state.traceId ? prior.route : undefined;
    if (!route) {
      const routeStart = Date.now();
      const routeStartEvt = await this.emit(
        state,
        "step.started",
        { step_name: "task_route", step_id: "route" },
        "system"
      );
      const trace = state.traceId;
      const plan = planHybridRoute(state, classifyFromMessages(state.messages), user?.content ?? "");
      route = plan.prompt ? await this.classifyTaskWithModel(state, plan, routeStartEvt.event_id) : plan.fallback;
      if (state.status !== "running" || state.traceId !== trace) return;
      const capability = modelRouter.getCapability(state.modelId);
      if (!await this.bootstrapSkill(state, route)) return;
      this.turnRoutes.set(state, { traceId: state.traceId, route });
      const policy = buildInferencePolicy(scopedRoute(state, route), capability);
      const localExecution = route.localReply || state.activeSkillId === SELF_MANAGEMENT ||
        route.reason === "self_management" || (route.reason === "history_help" && !state.activeSkillId);
      await this.emit(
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
          execution_mode: localExecution ? (route.classifier ? "hybrid" : "local") : "model",
          ...(!localExecution && { thinking: policy.thinking, prompt_suppress_thinking: policy.promptSuppressThinking }),
          duration_ms: Math.max(0, Date.now() - routeStart)
        },
        "system",
        routeStartEvt.event_id
      );
      logger.info("runner", `route run=${runId} -> ${route.complexity}`, {
        source: route.source,
        reason: route.reason
      });
    }

    if (state.status !== "running") return;
    if (route.localReply) return this.localReply(state, route.localReply);
    if (route.source === "heuristic" && route.reason === "history_help" && !state.activeSkillId) {
      const skill = skillRegistry.getSkill(SELF_MANAGEMENT);
      const available = skill?.enabled && !skill.issue && skill.source === "builtin";
      await this.localReply(state, available ? managementHelp : "请先在本机技能页启用「Zora 自管理」，再统计或清理历史对话。");
      return;
    }
    if (route.reason === "self_management" && state.activeSkillId !== SELF_MANAGEMENT) {
      await this.localReply(state, "本条消息未启用 Zora 自管理。请在技能页启用后手动选择，或打开自动匹配。");
      return;
    }
    if (state.activeSkillId === SELF_MANAGEMENT) {
      await this.executeManagement(state, route);
      return;
    }

    // A direct answer is one iteration of the same loop, with no callable tools.
    while (true) {
      state = runStore.require(runId);

      if (state.status === "cancelled") {
        await this.emit(state, "run.cancelled", { status: "cancelled" }, "system");
        await this.completeSkill(state, "cancelled");
        return;
      }
      if (state.status === "paused" || state.status === "waiting_for_approval") {
        return;
      }
      if (state.status === "completed" || state.status === "failed") {
        return;
      }

      const budget = checkBudgets(state);
      if (!budget.ok) {
        await this.failRun(runId, budget.reason ?? "Budget exceeded");
        return;
      }

      runStore.incrementSteps(runId);
      state = runStore.require(runId);

      const backend = modelRouter.getBackend(state.modelId);
      const allowed = modelRouter.validatePrivacyPolicy(backend, state.privacyMode);
      if (!allowed) {
        const err = `Security Policy Violation: Cloud model "${backend.name}" is blocked under LocalOnly mode.`;
        auditRepository.addAuditEvent(runId, "system", "policy.violation", {
          backend_id: backend.id,
          backend_name: backend.name,
          privacy_mode: state.privacyMode
        });
        await this.failRun(runId, err);
        return;
      }

      const policy = buildInferencePolicy(scopedRoute(state, route), modelRouter.getCapability(state.modelId));
      if (state.skill && !skillRegistry.valid(state.skill)) {
        await this.failRun(runId, "技能已停用或文件校验失败");
        return;
      }
      const context = await this.assembleContextWithTelemetry(state, policy, backend);
      if (!context || runStore.get(runId)?.status !== "running") return;
      runStore.incrementModelCalls(runId);

      const modelResult = await this.streamAssistant(runId, context.messages, policy, backend);
      if (modelResult.kind === "failed" || runStore.get(runId)?.status !== "running") return;
      if (modelResult.kind === "paused") return;

      if (modelResult.kind === "final") {
        await this.completeRun(runId, modelResult.text);
        return;
      }

      if (modelResult.kind === "tool_call") {
        const advertised = context.tools.some((tool) => tool.name === modelResult.toolCall.toolName);
        const shouldContinue = await this.handleToolCall(runId, modelResult.toolCall, advertised);
        if (!shouldContinue) return;
        continue;
      }
    }
  }

  // The image tool is the entire turn. Neither planning nor completion calls chat.
  private async executeDirectImage(state: RunState, user: AgentMessage) {
    const trace = state.traceId;
    let id = this.imageCalls.get(user);
    if (!id) {
      const budget = checkBudgets(state, false);
      if (!budget.ok) return this.failRun(state.id, budget.reason ?? "Budget exceeded");
      const routeStart = Date.now();
      const started = await this.emit(state, "step.started", { step_name: "task_route", step_id: "route" }, "system");
      await this.emit(state, "step.finished", {
        step_name: "task_route", step_id: "route", complexity: "simple", intent: "execution",
        source: "heuristic", reason: "image_direct", thinking: "off", tool_mode: "selective",
        tool_names: ["image.generate"], duration_ms: Date.now() - routeStart
      }, "system", started.event_id);
      if (state.status !== "running" || state.traceId !== trace || this.imageCalls.has(user)) return;
      runStore.incrementSteps(state.id);
      id = newId("tc");
      this.imageCalls.set(user, id);
      const input = directImageInput(user.content, modelRouter.getActiveImageEndpoint());
      if (!await this.handleToolCall(state.id, {
        id, runId: state.id, toolName: "image.generate", input, createdAt: Date.now()
      }, true)) return;
    }
    if (state.traceId !== trace || state.status !== "running") return;
    // Resuming an approved or paused request must never generate a second image.
    const outcome = state.messages.findLast(m => m.role === "tool" && m.toolCallId === id);
    if (!outcome) return;
    if (outcome.toolStatus !== "completed") return this.failRun(state.id, outcome.content);
    await this.completeRun(state.id, "");
  }

  // These fixed operations never send history or a cleanup plan to a model.
  private async executeManagement(state: RunState, route: RouteResult) {
    const traceId = state.traceId!;
    const request = route.management ?? managementRequest(state.messages.findLast(m => m.role === "user")?.content ?? "");
    if (!request || route.intent !== "execution" || route.reason !== "self_management") {
      await this.localReply(state, managementHelp);
      return;
    }
    let session = this.managementTurns.get(state);
    if (!session || session.traceId !== traceId) {
      session = { traceId, turn: new ManagementTurn(state, request, this.options.onHistoryRemoved) };
      this.managementTurns.set(state, session);
    }
    while (state.status === "running" && state.traceId === traceId && state.activeSkillId === SELF_MANAGEMENT) {
      const step = session.turn.next();
      if ("message" in step) {
        if (step.failed) await this.failRun(state.id, step.message);
        else await this.localReply(state, step.message);
        return;
      }
      const budget = checkBudgets(state, false);
      if (!budget.ok) {
        await this.failRun(state.id, budget.reason ?? "Budget exceeded");
        return;
      }
      runStore.incrementSteps(state.id);
      const allowed = scopedRoute(state, route).toolNames?.includes(step.call.toolName) === true;
      if (!await this.handleToolCall(state.id,step.call,allowed)) return;
    }
  }

  private async localReply(state: RunState, text: string) {
    const id = newId("msg");
    const trace = state.traceId;
    const message = { message_id: id, role: "assistant" };
    await this.emit(state, "message.started", message);
    if (state.status !== "running" || state.traceId !== trace) return;
    await this.emit(state, "message.delta", { ...message, delta: text });
    if (state.status !== "running" || state.traceId !== trace) return;
    messageRepository.addMessage(id,state.id,"assistant",{text});
    runStore.addMessage(state.id,{id,role:"assistant",content:text,createdAt:Date.now()});
    await this.emit(state,"message.completed",message);
    if (state.status === "running" && state.traceId === trace) await this.completeRun(state.id,text);
  }

  private async classifyTaskWithModel(state: RunState, plan: RoutingPlan, parentId: string): Promise<RouteResult> {
    const { prompt, parse, fallback } = plan;
    const backend = modelRouter.getBackend(state.modelId);
    const lastUser = state.messages.findLast(m => m.role === "user")?.content;
    if (!prompt || !parse || !lastUser || backend.type === "mock" || isKillSwitchEngaged() ||
        !checkBudgets(state).ok || !modelRouter.validatePrivacyPolicy(backend, state.privacyMode) ||
        (state.privacyMode === "allow_lan" && (!("endpoint" in backend) ||
          !validateEndpointPrivacy(String(backend.endpoint), state.privacyMode).allowed))) return fallback;
    const policy = buildInferencePolicy("simple", modelRouter.getCapability(state.modelId));
    policy.thinking = "off";
    policy.promptSuppressThinking = true;
    const trace = state.traceId;
    const started = Date.now();
    const fields = { purpose: "routing", model_id: backend.id, model_name: backend.name };
    const span = await this.emit(state, "model.started", fields, "model", parentId);
    if (state.status !== "running" || trace !== state.traceId) return fallback;
    const signal = AbortSignal.any([
      this.runAborts.get(state.id)!.signal, getKillAbortSignal(),
      AbortSignal.timeout(Math.max(1, Math.min(12000, state.budgets.maxRuntimeMs - (started - state.counters.startedAt))))
    ]);
    runStore.incrementModelCalls(state.id);
    let parsed: RouteResult | null = null;
    try {
      const stream = backend.generateStream({
        model: backend.id, stream: true, policy, temperature: 0, signal,
        messages: [{ role: "system", content: prompt }, { role: "user", content: lastUser }]
      });
      let text = "";
      for await (const chunk of stream) {
        if (signal.aborted || chunk.error || chunk.toolCall) throw new Error("invalid classification");
        text += chunk.text ?? "";
        if (text.length > 2048) throw new Error("oversize classification");
      }
      if (!signal.aborted) parsed = parse(text);
    } catch {
      // Never log classifier input or output, or execute a partial tool call.
    }
    if (state.traceId !== trace || state.status !== "running") return fallback;
    await this.emit(state, parsed ? "model.completed" : "model.failed",
      { ...fields, duration_ms: Date.now()-started, ...(parsed ? {} : {error:"路由解析失败，已回退"}) }, "model", span.event_id);
    return parsed ? { ...parsed, classifier: parsed.localReply ? "clarify" : "matched" }
      : { ...fallback, classifier: "failed" };
  }

  private async streamAssistant(
    runId: string,
    messages: ModelMessage[],
    policy: InferencePolicy,
    backend: ModelBackend
  ): Promise<
    | { kind: "final"; text: string }
    | { kind: "tool_call"; toolCall: ToolCallRequest }
    | { kind: "failed" }
    | { kind: "paused" }
  > {
    let state = runStore.require(runId);
    const traceId = state.traceId;
    const interrupted = () => {
      const current = runStore.get(runId);
      return !current || current.traceId !== traceId || current.status === "cancelled" || current.status === "paused";
    };
    if (interrupted()) return { kind: "paused" };
    const assistantMsgId = newId("msg");
    const reasoningMsgId = newId("reason");
    const modelStart = Date.now();
    let firstTokenAt: number | undefined;
    const modelStartEvt = await this.emit(
      state,
      "model.started",
      {
        model_id: backend.id,
        model_name: backend.name,
        step: state.counters.steps
      },
      "model"
    );
    const modelSpanId = modelStartEvt.event_id;
    let reasoningOpen = false;
    let reasoningObserved = false;
    let resolved: Record<string, unknown> = {};
    const parameters = () => modelParameterTrace(policy, resolved, reasoningObserved);
    // Emit reasoning.* only when the model actually streams reasoning content.
    const openReasoning = async () => {
      if (reasoningOpen) return;
      reasoningOpen = true;
      await this.emit(
        state,
        "reasoning.started",
        { message_id: reasoningMsgId },
        "agent",
        modelSpanId
      );
      await this.emit(
        state,
        "reasoning.message.started",
        { message_id: reasoningMsgId, role: "reasoning" },
        "agent",
        modelSpanId
      );
    };
    const closeReasoning = async () => {
      if (!reasoningOpen) return;
      await this.emit(
        state,
        "reasoning.message.completed",
        { message_id: reasoningMsgId },
        "agent",
        modelSpanId
      );
      await this.emit(
        state,
        "reasoning.completed",
        { message_id: reasoningMsgId },
        "agent",
        modelSpanId
      );
      reasoningOpen = false;
    };

    await this.emit(
      state,
      "message.started",
      { message_id: assistantMsgId, role: "assistant" },
      "agent",
      modelSpanId
    );

    try {
      if (interrupted()) return {kind: "paused"};
      const stream = backend.generateStream({
        model: backend.id,
        messages,
        stream: true,
        onParameters: fields => { resolved = fields; },
        policy
      });
      const result = await Promise.race([
        collectModelResult(stream, {
          runId,
          messageId: assistantMsgId,
          skillId: state.activeSkillId,
          onReasoningDelta: async (delta) => {
            reasoningObserved = true;
            if (interrupted()) throw new RunPausedError();
            firstTokenAt ??= Date.now();
            // Model produced thinking → show in UI as 思考中
            await openReasoning();
            await this.emit(
              state,
              "reasoning.message.delta",
              { message_id: reasoningMsgId, delta },
              "agent",
              modelSpanId
            );
          },
          onDelta: async (messageId, delta) => {
            if (interrupted()) throw new RunPausedError();
            firstTokenAt ??= Date.now();
            await closeReasoning();
            await this.emit(
              state,
              "message.delta",
              { message_id: messageId, role: "assistant", delta },
              "agent",
              modelSpanId
            );
          }
        }),
        new Promise<never>((_, reject) => {
          setTimeout(
            () => reject(new Error("Model stream timed out after 120000ms")),
            120_000
          );
        })
      ]);
      await closeReasoning();

      if (interrupted()) {
        return { kind: "paused" };
      }

      const modelDurationMs = Math.max(0, Date.now() - modelStart);
      const ttftMs =
        firstTokenAt !== undefined ? Math.max(0, firstTokenAt - modelStart) : undefined;

      if (result.type === "tool_call") {
        // The model can emit a native call or a text marker even on a no-tools turn.
        if (!permitsTool(policy, result.toolCall.toolName)) {
          throw new Error("Tool call outside the current turn's permitted scope");
        }
        // Keep the internal call/result pair for model history. The UI renders
        // tool.* events, so it needs no synthetic "Calling tool" prose.
        const planText = `Calling tool ${result.toolCall.toolName}…`;
        await this.emit(
          state,
          "message.completed",
          {
            message_id: assistantMsgId,
            role: "assistant"
          },
          "agent",
          modelSpanId
        );
        await this.emit(
          state,
          "model.completed",
          {
            model_id: backend.id,
            model_name: backend.name,
            duration_ms: modelDurationMs,
            ttft_ms: ttftMs,
            parameters: parameters(),
            outcome: result.type
          },
          "model",
          modelSpanId
        );
        runStore.addMessage(runId, {
          id: assistantMsgId,
          role: "assistant",
          content: planText,
          createdAt: Date.now()
        });
        messageRepository.addMessage(assistantMsgId, runId, "assistant", {
          text: planText
        });
        return { kind: "tool_call", toolCall: result.toolCall };
      }

      const rawText = result.type === "final" ? result.text : result.delta;
      const text = rawText?.trim() ? rawText : "（模型未返回文本）";
      if (!rawText?.trim()) {
        await this.emit(
          state,
          "message.delta",
          {
            message_id: assistantMsgId,
            role: "assistant",
            delta: text
          },
          "agent",
          modelSpanId
        );
      }
      await this.emit(
        state,
        "message.completed",
        {
          message_id: assistantMsgId,
          role: "assistant"
        },
        "agent",
        modelSpanId
      );
      await this.emit(
        state,
        "model.completed",
        {
          model_id: backend.id,
          model_name: backend.name,
          duration_ms: modelDurationMs,
          ttft_ms: ttftMs,
          parameters: parameters(),
          outcome: result.type
        },
        "model",
        modelSpanId
      );
      runStore.addMessage(runId, {
        id: assistantMsgId,
        role: "assistant",
        content: text,
        createdAt: Date.now()
      });
      messageRepository.addMessage(assistantMsgId, runId, "assistant", { text });
      return { kind: "final", text };
    } catch (err: unknown) {
      if (err instanceof RunPausedError || interrupted()) {
        return { kind: "paused" };
      }
      const message = err instanceof Error ? err.message : "Model inference failed";
      logger.error("runner", `Model error run=${runId}`, { error: message });
      await closeReasoning();
      await this.emit(
        state,
        "message.completed",
        {
          message_id: assistantMsgId,
          role: "assistant"
        },
        "agent",
        modelSpanId
      );
      await this.emit(
        state,
        "model.failed",
        {
          model_id: backend.id,
          model_name: backend.name,
          duration_ms: Math.max(0, Date.now() - modelStart),
          parameters: parameters(),
          error: message
        },
        "model",
        modelSpanId
      );
      await this.failRun(runId, `LLM inference failed: ${message}`);
      return { kind: "failed" };
    }
  }

  private async handleToolCall(
    runId: string, toolCall: ToolCallRequest, advertised: boolean
  ): Promise<boolean> {
    let state = runStore.require(runId);
    runStore.incrementToolCalls(runId);
    state = runStore.require(runId);

    toolCall.skillId = state.activeSkillId;

    const risk = effectiveRisk(state, toolCall);

    toolCallRepository.addToolCall(
      toolCall.id,
      runId,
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

    if (isKillSwitchEngaged()) {
      await this.recordToolOutcome(state, toolCall, deniedOutcome("kill_switch_engaged"));
      return true;
    }

    if (decision === "denied") {
      await this.recordToolOutcome(state, toolCall, deniedOutcome("tool_denied"));
      return true;
    }

    if (!advertised || !canDispatchSkill(state, toolCall)) {
      await this.recordToolOutcome(state, toolCall, dispatchOutcome(toolCall, {
        ok: false, error: "Tool unavailable under current configuration or privacy policy."
      }));
      return true;
    }
    const imageLayout = toolCall.toolName === "image.generate"
      ? imageLayoutForRequest(modelRouter.getActiveImageEndpoint(), toolCall.input,
          requestedImageSize(state.messages.findLast(m => m.role === "user")?.content ?? ""))
      : undefined;
    const summary = toolCall.toolName === DELETE
      ? "Zora 自管理 · " + (preview as {scope:string}).scope
      : (state.skill ? state.skill.metadata.name + " · " : "") + "Agent 计划执行工具 " + toolCall.toolName;
    const requestPayload = {
      tool_call_id: toolCall.id,
      tool_name: toolCall.toolName,
      risk,
      requires_approval: decision === "requires_approval",
      skill_id: toolCall.skillId ?? null,
      ...(imageLayout && { image_layout: imageLayout }),
      preview
    };
    if (decision === "requires_approval") {
      const approvalId = newId("appr");
      approvalRepository.addApproval(
        approvalId,
        runId,
        toolCall.id,
        summary,
        { toolName: toolCall.toolName, risk, ...((preview as object) ?? {}) }
      );
      runStore.setWaitingForApproval(runId, approvalId, toolCall);
      runStore.setStatus(runId, "waiting_for_approval");

      await this.emit(state, "tool.requested", requestPayload, "system");
      await this.emit(state, "run.status_changed", { status: "waiting_for_approval" }, "system");
      await this.emit(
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

    // Auto-approved path
    await this.emit(state, "tool.requested", requestPayload, "system");

    await this.executeToolAndRecord(runId, toolCall);
    return true;
  }

  private async recordToolOutcome(
    state: RunState,
    call: ToolCallRequest,
    outcome: ToolOutcome,
    parentEventId?: string,
    durationMs?: number
  ): Promise<void> {
    const { status, summary, result, reason, userDenied } = outcome;
    const kind = status === "completed" ? "tool_result" : status === "failed"
      ? "tool_failed" : userDenied ? "user_denied" : "tool_denied";
    const metadata = { toolCallId: call.id, toolName: call.toolName, createdAt: Date.now() };
    const fields = { tool_call_id: call.id, tool_name: call.toolName };
    const messageId = newId("msg");

    try {
      await this.emit(
        state,
        `tool.${status}`,
        { ...fields, duration_ms: durationMs, result, reason },
        userDenied ? "system" : "tool",
        parentEventId,
        {
          persist: () => {
            toolCallRepository.completeToolCall(call.id, result, status);
            messageRepository.addMessage(messageId, state.id, "tool", {
              ...fields,
              text: summary,
              tool_status: status
            });
          },
          apply: () => {
            runStore.addObservation(state.id, {
              ...metadata,
              id: newId("obs"),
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
      await this.failRun(state.id, `Failed to persist tool outcome: ${msg}`);
    }
  }

  private async executeToolAndRecord(runId: string, toolCall: ToolCallRequest): Promise<void> {
    const state = runStore.require(runId);
    if (state.status !== "running") {
      if (state.status === "paused") {
        runStore.update(runId, { approvedToolCall: toolCall });
      } else if (state.status === "cancelled") {
        toolCallRepository.completeToolCall(
          toolCall.id,
          { error: "Run cancelled before tool dispatch." },
          "cancelled"
        );
      }
      return;
    }

    const toolStart = Date.now();
    const toolStartEvt = await this.emit(
      state,
      "tool.started",
      { tool_call_id: toolCall.id, tool_name: toolCall.toolName },
      "tool"
    );

    const statusAfterStart = runStore.get(runId)?.status;
    if (statusAfterStart !== "running") {
      if (statusAfterStart === "cancelled") {
        toolCallRepository.completeToolCall(
          toolCall.id,
          { error: "Run cancelled before tool dispatch." },
          "cancelled"
        );
      } else if (statusAfterStart === "paused") {
        runStore.update(runId, { approvedToolCall: toolCall });
      }
      return;
    }

    if (isKillSwitchEngaged()) {
      await this.recordToolOutcome(state, toolCall, deniedOutcome("kill_switch_engaged"), toolStartEvt.event_id);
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
        (decision === "requires_approval" && !this.approved.has(toolCall))) {
      await this.recordToolOutcome(state, toolCall, deniedOutcome("tool_denied"), toolStartEvt.event_id);
      return;
    }

    // Persist 'running' before side-effectful dispatch so DB outcome failures never allow re-execution.
    toolCallRepository.markToolCallRunning(toolCall.id);

    const combinedToolAbort = new AbortController();
    const killSig = getKillAbortSignal();
    const runSig = this.runAborts.get(runId)?.signal;
    if (killSig.aborted || runSig?.aborted) {
      combinedToolAbort.abort();
    }
    const onAbort = () => combinedToolAbort.abort();
    killSig.addEventListener("abort", onAbort, { once: true });
    runSig?.addEventListener("abort", onAbort, { once: true });

    let dispatch;
    try {
      const user = state.messages.findLast(m => m.role === "user");
      const direct = user && this.imageCalls.get(user) === toolCall.id;
      dispatch = await dispatchTool(toolCall, {
        imageAttachments: direct ? user.attachments : undefined,
        allowLocalImages: !state.remote && !state.browser,
        exactImageSize: toolCall.toolName === "image.generate"
          ? requestedImageSize(state.messages.findLast(m => m.role === "user")?.content ?? "")
          : undefined,
        timeoutMs: state.budgets.toolTimeoutMs,
        signal: combinedToolAbort.signal,
        privacyMode: state.privacyMode
      });
    } finally {
      killSig.removeEventListener("abort", onAbort);
      runSig?.removeEventListener("abort", onAbort);
    }
    const toolDurationMs = Math.max(0, Date.now() - toolStart);

    await this.recordToolOutcome(
      state, toolCall, dispatchOutcome(toolCall, dispatch), toolStartEvt.event_id, toolDurationMs
    );
  }

  async resolveApproval(approvalId: string, decision: "approved" | "denied"): Promise<void> {
    const state = runStore.findByApprovalId(approvalId);
    if (!state || state.status !== "waiting_for_approval") {
      throw new Error(`No active run found for approval_id: ${approvalId}`);
    }
    const runId = state.id;
    const toolCall = state.pendingToolCall;
    if (!toolCall) {
      throw new Error(`No pending tool call for approval ${approvalId}`);
    }

    if (decision === "denied") {
      const denied = deniedOutcome("User denied execution permission.", true);
      const deniedMsgId = newId("msg");
      const now = Date.now();
      await this.emit(
        state,
        "approval.resolved",
        { approval_id: approvalId, decision },
        "system",
        state.rootEventId,
        {
          persist: () => {
            approvalRepository.resolveApproval(approvalId, "denied");
            toolCallRepository.completeToolCall(toolCall.id, denied.result, "denied");
            messageRepository.addMessage(deniedMsgId, runId, "tool", {
              tool_call_id: toolCall.id,
              tool_name: toolCall.toolName,
              text: denied.summary,
              tool_status: "denied"
            });
            runRepository.updateRunStatus(runId, "running");
          },
          apply: () => {
            runStore.addObservation(runId, {
              id: newId("obs"),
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
          }
        }
      );

      await this.emit(
        state,
        "tool.denied",
        {
          tool_call_id: toolCall.id,
          tool_name: toolCall.toolName,
          result: denied.result,
          reason: denied.reason
        },
        "system"
      );

      if (runStore.get(runId)?.status !== "running") return;
      await this.executeRun(runId);
      return;
    }

    await this.emit(
      state,
      "approval.resolved",
      { approval_id: approvalId, decision },
      "system",
      state.rootEventId,
      {
        persist: () => {
          approvalRepository.resolveApproval(approvalId, "approved");
          runRepository.updateRunStatus(runId, "running");
        },
        apply: () => {
          this.approved.add(toolCall);
          runStore.update(runId, {
            status: "running",
            pendingApprovalId: undefined,
            pendingToolCall: undefined,
            approvedToolCall: toolCall
          });
        }
      }
    );

    // If paused or cancelled during approval.resolved callback, preserve approvedToolCall for resume.
    if (runStore.get(runId)?.status !== "running") return;
    runStore.update(runId, { approvedToolCall: undefined });
    await this.executeToolAndRecord(runId, toolCall);
    if (runStore.get(runId)?.status === "cancelled") {
      await this.emit(state, "run.cancelled", { status: "cancelled" }, "system");
      return;
    }
    if (runStore.get(runId)?.status !== "running") return;
    await this.executeRun(runId);
  }

  private async assembleContextWithTelemetry(
    state: RunState,
    policy: InferencePolicy,
    backend: ModelBackend
  ): Promise<ModelContext | null> {
    const contextWindow =
      state.contextWindow ?? modelRouter.getContextWindow(state.modelId);
    const isCloudModel = modelRouter.isCloudBackend(backend);

    let context: ModelContext;
    try {
      context = contextBuilder.build(state, policy, { backend, contextWindow, isCloudModel });
    } catch (err) {
      if (err instanceof ContextBudgetExceededError) {
        logger.error("context", "Context budget exceeded before model call", {
          runId: state.id,
          estimatedTokens: err.estimatedTokens,
          availableInputBudget: err.availableInputBudget,
          contextWindow: err.contextWindow
        });
        await this.failRun(state.id, err.message);
        return null;
      }
      throw err;
    }

    let llmSummarized = false;
    const initialCompaction = context.budget.compaction;
    const llmEnabled = isLlmCompactionEnabled(
      state.enableLlmCompaction ?? this.options.enableLlmCompaction
    );
    if (
      llmEnabled &&
      initialCompaction.compacted &&
      initialCompaction.strategy === "rolling_summary" &&
      initialCompaction.summary &&
      context.compactionArchivedBatch?.length &&
      state.counters.modelCalls < state.budgets.maxModelCalls &&
      runStore.get(state.id)?.status === "running" &&
      backend.type !== "mock" &&
      modelRouter.validatePrivacyPolicy(backend, state.privacyMode)
    ) {
      runStore.incrementModelCalls(state.id);
      const semantic = await summarizeBatchWithLlm({
        archivedBatch: context.compactionArchivedBatch,
        previousSummary: state.compactionSummary,
        backend,
        privacyMode: state.privacyMode,
        modelId: state.modelId,
        enabled: true,
        signal: getKillAbortSignal()
      });
      if (semantic) {
        llmSummarized = true;
        const enriched = {
          ...initialCompaction.summary,
          mode: "llm" as const,
          semantic
        };
        runStore.update(state.id, { compactionSummary: enriched });
        const refreshed = runStore.require(state.id);
        context = contextBuilder.build(refreshed, policy, { backend, contextWindow, isCloudModel });
        if (context.budget.compaction.summary) {
          context.budget.compaction.summary = {
            ...context.budget.compaction.summary,
            mode: "llm",
            semantic
          };
        } else {
          context.budget.compaction.summary = enriched;
        }
      }
    }

    const { budget } = context;

    if (initialCompaction.compacted || budget.compaction.compacted || llmSummarized) {
      const summary = budget.compaction.summary ?? initialCompaction.summary;
      const strategy = initialCompaction.compacted
        ? initialCompaction.strategy
        : budget.compaction.strategy;
      const beforeTokens = initialCompaction.compacted
        ? initialCompaction.beforeTokens
        : budget.compaction.beforeTokens;
      const afterTokens = budget.compaction.afterTokens;
      const droppedMessages = initialCompaction.compacted
        ? initialCompaction.droppedCount
        : budget.compaction.droppedCount;
      if (summary) {
        runStore.update(state.id, { compactionSummary: summary });
        runSummaryRepository.saveSummary({
          id: newId("sum"),
          runId: state.id,
          summary,
          compactedUpToMessageId: summary.compactedUpToMessageId,
          messageCount: summary.messageCount,
          beforeTokens,
          afterTokens
        });
      }
      await this.emit(
        state,
        "context.compacted",
        {
          strategy,
          before_tokens: beforeTokens,
          after_tokens: afterTokens,
          dropped_messages: droppedMessages,
          llm_summarized: llmSummarized
        },
        "system"
      );
      logger.info("context", `Context compacted for run=${state.id}`, {
        strategy,
        beforeTokens,
        afterTokens,
        droppedMessages,
        llmSummarized
      });
    }

    if (budget.injectedMemoryIds.length > 0 && state.counters.modelCalls === 0) {
      await this.emit(
        state,
        "memory.injected",
        {
          memory_ids: budget.injectedMemoryIds,
          kinds: budget.injectedMemoryKinds,
          tokens: budget.breakdown.memory
        },
        "system"
      );
    }

    await this.emit(
      state,
      "context.assembled",
      {
        context_window: budget.contextWindow,
        estimated_tokens: budget.estimatedTokens,
        utilization: budget.utilization,
        breakdown: budget.breakdown,
        injected_memory_count: budget.injectedMemoryIds.length
      },
      "system"
    );

    return context;
  }

  private async completeRun(runId: string, finalText: string): Promise<void> {
    this.runAborts.delete(runId);
    const state = runStore.setStatus(runId, "completed");
    const managed = state.activeSkillId === SELF_MANAGEMENT;
    await this.completeSkill(state, "completed");
    if (!managed) this.recordEpisodeIfWorthy(state, finalText);
    await this.emit(
      state,
      "run.completed",
      {
        status: "completed",
        duration_ms: Math.max(0, Date.now() - state.counters.startedAt)
      },
      "system"
    );
  }

  private recordEpisodeIfWorthy(state: RunState, finalText: string): void {
    // Minimal-write principle: only write episodic summary when tools were executed
    if (state.counters.toolCalls === 0) return;
    const firstUser = state.messages.find((m) => m.role === "user" && !m.directImage)?.content?.trim() ?? "";
    if (!firstUser || !finalText.trim()) return;
    try {
      const toolsUsed = Array.from(
        new Set(
          state.observations
            .map((o) => o.toolName)
            .filter((n): n is string => Boolean(n))
        )
      );
      const cleanFinal = finalText
        .replace(/\[tool_result[^\]]*\][\s\S]*/g, "")
        .replace(/\s+/g, " ")
        .trim()
        .slice(0, 180);
      const episodeSummary = `任务「${firstUser.slice(0, 80)}」使用工具 [${toolsUsed.join(", ")}] 完成${cleanFinal ? `：${cleanFinal}` : ""}`;
      memoryStore.write({
        kind: "episode",
        content: episodeSummary,
        summary: episodeSummary,
        source: "agent",
        scope: "device",
        privacyClass: "private",
        ttlMs: 60 * 24 * 60 * 60 * 1000,
        metadata: { runId: state.id, tools: toolsUsed }
      });
    } catch {
      // Never fail a completed run if episode memory write hits a safety guard
    }
  }

  private async failRun(runId: string, error: string): Promise<void> {
    this.runAborts.delete(runId);
    const state = runStore.setStatus(runId, "failed", error);
    await this.completeSkill(state, "failed");
    await this.emit(
      state,
      "run.failed",
      {
        status: "failed",
        error,
        duration_ms: Math.max(0, Date.now() - state.counters.startedAt)
      },
      "system"
    );
  }

  private async completeSkill(state: RunState, status: "completed" | "failed" | "cancelled") {
    const id = state.skillActivationId;
    const pack = state.skill;
    if (!id || !pack) return;
    await this.emit(state, "skill.completed", {
      status, skill_id: pack.metadata.id, activation_id: id, version: pack.metadata.version, digest: pack.digest
    }, "system", state.rootEventId, {
      persist: () => skillRepository.completeSkillActivation(id, status),
      apply: () => {
        this.managementTurns.delete(state);
        state.skillActivationId = undefined;
        state.skill = undefined;
        state.activeSkillId = undefined;
        skillRegistry.release(pack);
      }
    });
  }
}
