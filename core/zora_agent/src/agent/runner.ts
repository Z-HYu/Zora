import { toolSurface, toolUpdate } from "../events/surfaces";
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
  eventRepository,
  messageRepository,
  toolCallRepository,
  approvalRepository,
  skillRepository,
  runRepository,
  threadSummaryRepository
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
import type { ModelBackend } from "../models/types";
import type { ZoraEvent, ZoraEventType } from "../events/protocol";
import type { EventBus, EventTransition } from "./events";
import { collectModelResult } from "./output_parser";
import { buildInferencePolicy, permitsTool, type InferencePolicy } from "../models/policy";
import {
  classifyFromMessages,
  restoreModelRoute,
  type RouteResult
} from "./task_router";
import { runStore, threadStore, type CreateRunInput } from "./store";
import type { AgentMessage, RunState, ToolCallRequest } from "./state";

export interface RunnerOptions {
  onHistoryRemoved?: (ids: string[]) => void;
  events: EventBus;
  /** Artificial pacing between events for UI (ms). 0 in tests. */
  eventDelayMs?: number;
  /** Optional explicit switch for LLM rolling semantic compaction (default: off unless env/run enables). */
  enableLlmCompaction?: boolean;
}

class RunPausedError extends Error {}

/** A command guard failed before this request could produce side effects. */
export class InvalidRunCommand extends Error {}

export class AgentRunner {
  private readonly imageCalls = new WeakMap<AgentMessage, string>();
  private readonly managementTurns = new WeakMap<RunState, ManagementTurn>();
  private readonly approved = new WeakSet<ToolCallRequest>();
  private eventDelayMs: number;
  private readonly runAborts = new Map<string, AbortController>();
  private readonly turnRoutes = new WeakMap<RunState, RouteResult>();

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
    if (runStore.get(state.id) !== state || (state.status === "cancelled" &&
        !["run.cancelled", "approval.resolved", "skill.completed"].includes(type))) throw new RunPausedError();
    const evt = await this.events.publish(type, payload, {
      runId: state.id,
      threadId: state.threadId,
      source,
      transition,
      traceId: state.traceId,
      parentEventId:
        type === "run.started" ? undefined : (parentEventId ?? state.rootEventId)
    });
    if (this.eventDelayMs > 0) {
      await new Promise((r) => setTimeout(r, this.eventDelayMs));
    }
    return evt;
  }

  /** Creates a new execution even when a previous turn belongs to this thread. */
  createRun(input: CreateRunInput): RunState {
    return runStore.create(input);
  }

  /** Restores paused turns and outstanding approvals before accepting commands. */
  recoverInterruptedRuns(): void {
    for (const row of runRepository.getActiveRuns()) {
      if (runStore.get(row.id)) continue;
      eventRepository.recoverFrames(row.id);
      const state = runStore.hydrateFromDb(row.id)!;
      const user = state.messages.findLast(m => m.runId === row.id && m.role === "user");
      const skill = skillRepository.getActiveForRun(row.id);
      // Skill pins and in-flight tool side effects cannot be resumed after exit.
      if (user && state.rootEventId && !skill && !user.directImage &&
          (state.status === "paused" || (state.status === "waiting_for_approval" && state.pendingToolCall))) {
        this.runAborts.set(row.id, new AbortController());
        if (state.approvedToolCall) this.approved.add(state.approvedToolCall);
        continue;
      }
      if (skill) skillRepository.completeSkillActivation(skill.id, "cancelled");
      this.cancelRun(row.id, "interrupted");
      runStore.delete(row.id);
    }
  }

  getRun(runId: string): RunState | undefined {
    return runStore.get(runId);
  }

  /** Stops execution synchronously. The returned promise tracks cancellation publication. */
  cancelRun(runId: string, reason?: string): Promise<RunState> {
    const state = runStore.require(runId);
    if (["completed", "failed", "cancelled"].includes(state.status)) return Promise.resolve(state);
    this.runAborts.get(runId)?.abort();
    this.runAborts.delete(runId);
    const openSurface = eventRepository.openToolSurface(runId);
    if (openSurface) void this.emit(state, "activity.delta", toolUpdate(openSurface, "cancelled"), "system");
    const approvalId = state.pendingApprovalId;
    const toolCallId = state.pendingToolCall?.id;
    sqlite.transaction(() => {
      if (approvalId) approvalRepository.resolveApproval(approvalId, "cancelled");
      toolCallRepository.cancelOpenForRun(runId);
    })();
    runStore.update(runId, {
      status: "cancelled",
      executingToolCallId: undefined,
      pendingApprovalId: undefined,
      pendingToolCall: undefined,
      approvedToolCall: undefined
    });
    if (approvalId) {
      void this.emit(state, "approval.resolved", {
        approval_id: approvalId, tool_call_id: toolCallId, decision: "cancelled"
      }, "system");
    }
    void this.completeSkill(state, "cancelled");
    const open = eventRepository.getOpenAssistantReply(runId);
    const partial = open?.text.trim() ? open : undefined;
    return this.emit(state, "run.cancelled", {
      status: "cancelled", reason, ...(partial && { interrupted_message_id: partial.id })
    }, "system", state.rootEventId, {
      persist: () => {
        runRepository.updateRunStatus(runId, "cancelled", { touchThread: reason !== "interrupted" });
      },
      apply: () => {
        if (partial && !state.messages.some(message => message.id === partial.id)) {
          runStore.addMessage(runId, {
            id: partial.id, role: "assistant", content: partial.text,
            status: "interrupted", createdAt: Date.now()
          });
        }
      }
    }).then(() => state);
  }

  /** Suspends model work and resolves after the pause event has been published. */
  pauseRun(runId: string): Promise<RunState> {
    const state = runStore.require(runId);
    if (state.status !== "running") {
      throw new InvalidRunCommand(`Cannot pause a run in state ${state.status}`);
    }
    if (state.executingToolCallId) throw new InvalidRunCommand("Cannot pause while a tool is running");
    return this.emit(state, "run.paused", { status: "paused" }, "system", state.rootEventId, {
      persist: () => runRepository.updateRunStatus(runId, "paused"),
      apply: () => {
        // Finish publishing the immutable user input before suspending the agent loop.
        if (state.rootEventId) {
          this.runAborts.get(runId)?.abort();
          this.runAborts.delete(runId);
        }
        runStore.update(runId, { status: "paused" });
      }
    }).then(() => state);
  }

  /** Calls onResumed when the running transition commits, before the turn finishes. */
  async resumeRun(runId: string, onResumed?: () => void): Promise<RunState> {
    const state = runStore.require(runId);
    if (state.status !== "paused") {
      throw new InvalidRunCommand(`Cannot resume a run in state ${state.status}`);
    }
    if (!state.rootEventId) {
      // The original loop is still publishing the user message.
      await this.enterRunning(state, undefined, onResumed);
    } else {
      await this.executeRun(runId, onResumed);
    }
    return state;
  }

  setRunModel(runId: string, modelId: string): RunState {
    if (!modelRouter.hasBackend(modelId)) {
      throw new InvalidRunCommand(`Model ${modelId} was not found`);
    }
    return runStore.setModelId(runId, modelId);
  }

  /** Cancels the active run before cascading deletion across every turn of this thread. */
  deleteThread(threadId: string): boolean {
    const thread = threadStore.get(threadId);
    if (!thread) return false;
    if (thread.activeRunId && runStore.get(thread.activeRunId)) this.cancelRun(thread.activeRunId);
    runStore.deleteThread(threadId);
    return threadStore.delete(threadId);
  }

  /** Starts a pending run once. Resume and approval decisions use the same execution. */
  async startRun(runId: string): Promise<void> {
    const state = runStore.require(runId);
    if (state.status === "cancelled") return;
    if (state.status !== "pending") throw new Error("RUN_ALREADY_STARTED");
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

  private async bootstrapSkill(state: RunState, route: RouteResult, signal: AbortSignal): Promise<boolean> {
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
    const activationId = crypto.randomUUID();
    const base = { skill_id: id, activation_id: activationId, selection: selection.mode,
      reason: match.reason, match_score: Math.round(match.score * 100) };
    await this.emit(state, "skill.matched", base, "system");
    if (signal.aborted || state.status !== "running") return false;
    try {
      const pack = skillRegistry.load(id);
      const window = state.contextWindow ?? modelRouter.getContextWindow(state.modelId);
      if (estimateTokens(pack.instructions) > window / 2) throw new SkillError("TOO_LARGE", "技能正文过长，请精简后重试");
      const details = { ...base, skill_name: pack.metadata.name, version: pack.metadata.version, digest: pack.digest };
      await this.emit(state, "skill.loaded", details, "system");
      if (signal.aborted || state.status !== "running") return false;
      if (!skillRegistry.valid(pack)) throw new SkillError("STALE","技能已变化，请重试");
      await this.emit(state, "skill.activated", details, "system", state.rootEventId, {
        persist: () => skillRepository.addSkillActivation(activationId, id, state.id, base.match_score, match.reason,
          { traceId: state.traceId, digest: pack.digest, version: pack.metadata.version, selection: selection.mode }),
        apply: () => {
          runStore.update(state.id, { activeSkillId: id, skillActivationId: activationId, skill: pack });
          skillRegistry.pin(pack, () => {
            if (state.skillActivationId !== activationId) return;
            this.cancelRun(state.id, "技能已停用，已发生的操作不会自动撤销");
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

  private async executeRun(runId: string, onResumed?: () => void): Promise<void> {
    const state = runStore.require(runId);
    try {
      await this.runLoop(state, onResumed);
    } catch (error) {
      if (runStore.get(runId) !== state || state.status === "cancelled") return;
      await this.failRun(runId, error instanceof Error ? error.message : String(error));
    }
  }

  private enterRunning(state: RunState, persistInput?: () => void, onResumed?: () => void) {
    const type = state.status === "pending" ? "run.started" : "run.status_changed";
    return this.emit(state, type, { status: "running" }, "system", state.rootEventId, {
      persist: () => {
        runRepository.updateRunStatus(state.id, "running");
        persistInput?.();
      },
      apply: () => {
        runStore.update(state.id, { status: "running" });
        onResumed?.();
      }
    });
  }

  private async runLoop(state: RunState, onResumed?: () => void): Promise<void> {
    const runId = state.id;
    let openReply = state.status === "paused" ? eventRepository.getOpenAssistantReply(runId) : undefined;
    const controller = this.runAborts.get(runId) ?? new AbortController();
    this.runAborts.set(runId, controller);
    // A resumed execution can be running again before an earlier await returns.
    const { signal } = controller;
    const running = () => !signal.aborted && state.status === "running";
    if (state.status === "pending") {
      state.traceId = crypto.randomUUID();
      const user = state.messages.findLast(m => m.role === "user" && m.runId === runId);
      if (!user) throw new Error("Run requires user input");
      if (state.skillSelection?.mode !== "explicit" && isDirectImageRequest(user, state.input)) {
        user.directImage = true;
      }
      const message = { message_id: user.id, role: "user" };
      const attachments = user.attachments?.length ? { attachments: user.attachments } : {};
      const metadata = {
        privacy_mode: state.privacyMode,
        ...(user.directImage && { direct_image: true }),
        ...(state.skillSelection && { skill_selection: state.skillSelection }),
        ...((state.remote || state.browser) && { remote: true }),
        ...attachments
      };
      // Once the client can stop a started run, its submitted input must already be in history.
      const started = await this.enterRunning(state, () => {
        messageRepository.addMessage(user.id, runId, "user", { text: user.content, ...metadata });
      });
      if (signal.aborted) return;
      await this.emit(state, "message.started", { ...message, ...metadata }, "agent", started.event_id);
      if (signal.aborted) return;
      await this.emit(state, "message.delta", { ...message, delta: user.content }, "agent", started.event_id);
      if (signal.aborted) return;
      await this.emit(state, "message.completed", { ...message, ...attachments }, "agent", started.event_id);
      state.rootEventId = started.event_id;
      if (!running()) return;
      await this.emitInjectionHints(runId);
    } else {
      await this.enterRunning(state, undefined, onResumed);
    }

    // Resume any tool call approved right before a pause without re-requesting approval.
    if (running() && state.approvedToolCall) {
      await this.executeToolAndRecord(runId, state.approvedToolCall);
    }
    if (!running()) return;
    const user = state.messages.findLast(m => m.role === "user");
    if (user?.directImage) {
      await this.executeDirectImage(state, user);
      return;
    }
    let route = this.turnRoutes.get(state);
    if (!route && openReply) {
      route = restoreModelRoute(eventRepository.getTaskRoute(runId));
      if (route) this.turnRoutes.set(state, route);
    }
    if (!route) {
      const routeStart = Date.now();
      const routeStartEvt = await this.emit(
        state,
        "step.started",
        { step_name: "task_route", step_id: "route" },
        "system"
      );
      if (!running()) return;
      const plan = planHybridRoute(state, classifyFromMessages(state.messages), user?.content ?? "");
      route = plan.prompt ? await this.classifyTaskWithModel(state, plan, routeStartEvt.event_id) : plan.fallback;
      if (!running()) return;
      const capability = modelRouter.getCapability(state.modelId);
      if (!await this.bootstrapSkill(state, route, signal) || !running()) return;
      this.turnRoutes.set(state, route);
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

    if (!running()) return;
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
    while (running()) {
      const budget = checkBudgets(state);
      if (!budget.ok) {
        await this.failRun(runId, budget.reason ?? "Budget exceeded");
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
        await this.failRun(runId, err);
        return;
      }

      const policy = buildInferencePolicy(scopedRoute(state, route), modelRouter.getCapability(state.modelId));
      if (state.skill && !skillRegistry.valid(state.skill)) {
        await this.failRun(runId, "技能已停用或文件校验失败");
        return;
      }
      const context = await this.assembleContextWithTelemetry(state, policy, backend, signal, openReply?.text);
      if (!context || !running()) return;
      runStore.incrementModelCalls(runId);

      const modelResult = await this.streamAssistant(runId, context, policy, backend, openReply);
      // A later model call after tool execution owns a separate message.
      openReply = undefined;
      if (modelResult.kind === "failed" || !running()) return;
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
    const signal = this.runAborts.get(state.id)!.signal;
    let id = this.imageCalls.get(user);
    if (!id) {
      const budget = checkBudgets(state, false);
      if (!budget.ok) return this.failRun(state.id, budget.reason ?? "Budget exceeded");
      const routeStart = Date.now();
      const started = await this.emit(state, "step.started", { step_name: "task_route", step_id: "route" }, "system");
      if (signal.aborted) return;
      await this.emit(state, "step.finished", {
        step_name: "task_route", step_id: "route", complexity: "simple", intent: "execution",
        source: "heuristic", reason: "image_direct", thinking: "off", tool_mode: "selective",
        tool_names: ["image.generate"], duration_ms: Date.now() - routeStart
      }, "system", started.event_id);
      if (signal.aborted || state.status !== "running" || this.imageCalls.has(user)) return;
      runStore.incrementSteps(state.id);
      id = crypto.randomUUID();
      this.imageCalls.set(user, id);
      const input = directImageInput(user.content, modelRouter.getActiveImageEndpoint());
      if (!await this.handleToolCall(state.id, {
        id, runId: state.id, toolName: "image.generate", input, createdAt: Date.now()
      }, true)) return;
    }
    if (signal.aborted || state.status !== "running") return;
    // Resuming an approved or paused request must never generate a second image.
    const outcome = state.messages.findLast(m => m.role === "tool" && m.toolCallId === id);
    if (!outcome) return;
    if (outcome.toolStatus !== "completed") return this.failRun(state.id, outcome.content);
    await this.completeRun(state.id, "");
  }

  // These fixed operations never send history or a cleanup plan to a model.
  private async executeManagement(state: RunState, route: RouteResult) {
    const request = route.management ?? managementRequest(state.messages.findLast(m => m.role === "user")?.content ?? "");
    if (!request || route.intent !== "execution" || route.reason !== "self_management") {
      await this.localReply(state, managementHelp);
      return;
    }
    const signal = this.runAborts.get(state.id)!.signal;
    let session = this.managementTurns.get(state);
    if (!session) {
      session = new ManagementTurn(state, request, this.options.onHistoryRemoved);
      this.managementTurns.set(state, session);
    }
    while (!signal.aborted && state.status === "running" && state.activeSkillId === SELF_MANAGEMENT) {
      const step = session.next();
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

  /** Commit exactly the visible assistant text with its final event, including native calls. */
  private async finishAssistant(
    state: RunState,
    id: string,
    parentId?: string,
    call?: ToolCallRequest
  ): Promise<string> {
    const reply = eventRepository.getOpenAssistantReply(state.id);
    if (reply?.id !== id) throw new Error("Missing open assistant message");
    const fields = call ? { tool_call_id: call.id, tool_name: call.toolName } : {};
    await this.emit(state, "message.completed", {
      message_id: id, role: "assistant", ...fields
    }, "agent", parentId, {
      apply: () => runStore.addMessage(state.id, {
        id,
        role: "assistant",
        content: reply.text,
        toolCallId: call?.id,
        toolName: call?.toolName,
        createdAt: Date.now()
      })
    });
    return reply.text;
  }

  private async localReply(state: RunState, text: string) {
    const signal = this.runAborts.get(state.id)!.signal;
    const open = eventRepository.getOpenAssistantReply(state.id);
    const id = open?.id ?? crypto.randomUUID();
    const message = { message_id: id, role: "assistant" };
    if (!open) await this.emit(state, "message.started", message);
    if (signal.aborted || state.status !== "running") return;
    // Local replies are published as one atomic delta.
    if (!open?.text) await this.emit(state, "message.delta", { ...message, delta: text });
    if (signal.aborted || state.status !== "running") return;
    const reply = await this.finishAssistant(state, id);
    if (!signal.aborted && state.status === "running") await this.completeRun(state.id, reply);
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
    const started = Date.now();
    const fields = { purpose: "routing", model_id: backend.id, model_name: backend.name };
    const runSignal = this.runAborts.get(state.id)!.signal;
    const span = await this.emit(state, "model.started", fields, "model", parentId);
    if (runSignal.aborted || state.status !== "running") return fallback;
    const signal = AbortSignal.any([
      runSignal, getKillAbortSignal(),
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
    if (runSignal.aborted || state.status !== "running") return fallback;
    await this.emit(state, parsed ? "model.completed" : "model.failed",
      { ...fields, duration_ms: Date.now()-started, ...(parsed ? {} : {error:"路由解析失败，已回退"}) }, "model", span.event_id);
    return parsed ? { ...parsed, classifier: parsed.localReply ? "clarify" : "matched" }
      : { ...fallback, classifier: "failed" };
  }

  private async streamAssistant(
    runId: string,
    context: ModelContext,
    policy: InferencePolicy,
    backend: ModelBackend,
    openReply?: { id: string; text: string }
  ): Promise<
    | { kind: "final"; text: string }
    | { kind: "tool_call"; toolCall: ToolCallRequest }
    | { kind: "failed" }
    | { kind: "paused" }
  > {
    const state = runStore.require(runId);
    const signal = this.runAborts.get(runId)!.signal;
    const interrupted = () => signal.aborted || runStore.get(runId) !== state || state.status !== "running";
    if (interrupted()) return { kind: "paused" };
    const assistantMsgId = openReply?.id ?? crypto.randomUUID();
    const reasoningMsgId = crypto.randomUUID();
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
    if (interrupted()) return { kind: "paused" };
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
      if (interrupted()) return;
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
      if (interrupted()) return;
      await this.emit(
        state,
        "reasoning.completed",
        { message_id: reasoningMsgId },
        "agent",
        modelSpanId
      );
      reasoningOpen = false;
    };

    if (!openReply) {
      await this.emit(
        state,
        "message.started",
        { message_id: assistantMsgId, role: "assistant" },
        "agent",
        modelSpanId
      );
    }

    try {
      if (interrupted()) return {kind: "paused"};
      const stream = backend.generateStream({
        model: backend.id,
        messages: context.messages,
        stream: true,
        signal,
        onParameters: fields => { resolved = fields; },
        policy
      });
      const result = await Promise.race([
        collectModelResult(stream, {
          runId,
          messageId: assistantMsgId,
          replyPrefix: openReply?.text,
          echoPrefix: context.echoPrefix,
          skillId: state.activeSkillId,
          onReasoningDelta: async (delta) => {
            reasoningObserved = true;
            if (interrupted()) throw new RunPausedError();
            firstTokenAt ??= Date.now();
            // Model produced thinking → show in UI as 思考中
            await openReasoning();
            if (interrupted()) throw new RunPausedError();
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
            if (interrupted()) throw new RunPausedError();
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
      if (interrupted()) return { kind: "paused" };
      await closeReasoning();

      if (interrupted()) {
        return { kind: "paused" };
      }

      const modelDurationMs = Math.max(0, Date.now() - modelStart);
      const ttftMs =
        firstTokenAt !== undefined ? Math.max(0, firstTokenAt - modelStart) : undefined;

      const call = result.type === "tool_call" ? result.toolCall : undefined;
      if (call && !permitsTool(policy, call.toolName)) {
        throw new Error("Tool call outside the current turn's permitted scope");
      }
      if (result.type !== "tool_call" && !(result.type === "message_delta" ? result.delta : result.text).trim()) {
        await this.emit(
          state,
          "message.delta",
          { message_id: assistantMsgId, role: "assistant", delta: "（模型未返回文本）" },
          "agent",
          modelSpanId
        );
      }
      if (interrupted()) return { kind: "paused" };
      const text = await this.finishAssistant(state, assistantMsgId, modelSpanId, call);
      if (interrupted()) return { kind: "paused" };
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
      return call ? { kind: "tool_call", toolCall: call } : { kind: "final", text };
    } catch (err: unknown) {
      if (err instanceof RunPausedError || interrupted()) {
        return { kind: "paused" };
      }
      const message = err instanceof Error ? err.message : "Model inference failed";
      logger.error("runner", `Model error run=${runId}`, { error: message });
      await closeReasoning();
      if (interrupted()) return { kind: "paused" };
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
      await this.emit(state, "tool.args_delta", { tool_call_id: toolCall.id, delta: JSON.stringify(preview) });
      if (state.status !== "cancelled") await this.emit(state, "tool.arguments_completed", { tool_call_id: toolCall.id });
    };
    if (!blocked && decision === "requires_approval") {
      const approvalId = crypto.randomUUID();
      await this.emit(state, "tool.requested", requestPayload, "system", state.rootEventId, {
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
      await this.emit(state, "run.status_changed", { status: "waiting_for_approval" }, "system");
      if (state.pendingApprovalId !== approvalId) return false;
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

    const signal = this.runAborts.get(runId)!.signal;
    await this.emit(state, "tool.requested", requestPayload, "system", state.rootEventId, {
      persist: persistCall,
      apply: () => { if (!blocked) runStore.update(runId, { approvedToolCall: toolCall }); }
    });
    if (signal.aborted) return false;
    await emitArguments();
    if (signal.aborted) return false;
    if (blocked) await this.recordToolOutcome(state, toolCall, blocked);
    else await this.executeToolAndRecord(runId, toolCall);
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
    if (parentEventId) {
      await this.emit(state, "activity.delta", toolUpdate(call.id, status), "tool", parentEventId);
      if (state.status === "cancelled") return;
    }
    const kind = status === "completed" ? "tool_result" : status === "failed"
      ? "tool_failed" : userDenied ? "user_denied" : "tool_denied";
    const metadata = { toolCallId: call.id, toolName: call.toolName, createdAt: Date.now() };
    const fields = { tool_call_id: call.id, tool_name: call.toolName };
    const messageId = crypto.randomUUID();

    try {
      await this.emit(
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
            state.executingToolCallId = undefined;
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
      await this.failRun(state.id, `Failed to persist tool outcome: ${msg}`);
    }
  }

  private async executeToolAndRecord(runId: string, toolCall: ToolCallRequest): Promise<void> {
    const state = runStore.require(runId);
    if (state.status !== "running") return;
    const runSig = this.runAborts.get(runId)!.signal;
    state.executingToolCallId = toolCall.id;
    const toolStart = Date.now();
    const toolStartEvt = await this.emit(
      state,
      "tool.started",
      { tool_call_id: toolCall.id, tool_name: toolCall.toolName },
      "tool"
    );

    if (runSig.aborted || state.status !== "running") return;
    await this.emit(state, "activity.snapshot", toolSurface(toolCall.id, toolCall.toolName), "tool", toolStartEvt.event_id);
    if (runSig.aborted || state.status !== "running") return;
    runStore.update(runId, { approvedToolCall: undefined });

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

    const user = state.messages.findLast(m => m.role === "user");
    const direct = user && this.imageCalls.get(user) === toolCall.id;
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

    await this.recordToolOutcome(
      state, toolCall, dispatchOutcome(toolCall, dispatch), toolStartEvt.event_id, toolDurationMs
    );
  }

  /** Calls onResolved once after committing the decision, before any continued execution. */
  async resolveApproval(
    approvalId: string, decision: "approved" | "denied", onResolved?: () => void
  ): Promise<void> {
    const state = runStore.findByApprovalId(approvalId);
    if (!state || state.status !== "waiting_for_approval") {
      throw new InvalidRunCommand(`No active run found for approval_id: ${approvalId}`);
    }
    const runId = state.id;
    const signal = this.runAborts.get(runId)!.signal;
    const toolCall = state.pendingToolCall;
    if (!toolCall) {
      throw new InvalidRunCommand(`No pending tool call for approval ${approvalId}`);
    }

    if (decision === "denied") {
      const denied = deniedOutcome("User denied execution permission.", true);
      const deniedMsgId = crypto.randomUUID();
      const now = Date.now();
      await this.emit(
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
      await this.emit(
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
      await this.executeRun(runId);
      return;
    }

    await this.emit(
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
          this.approved.add(toolCall);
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
    await this.executeRun(runId);
  }

  private async assembleContextWithTelemetry(
    state: RunState,
    policy: InferencePolicy,
    backend: ModelBackend,
    signal: AbortSignal,
    replyPrefix?: string
  ): Promise<ModelContext | null> {
    const contextWindow =
      state.contextWindow ?? modelRouter.getContextWindow(state.modelId);
    const isCloudModel = modelRouter.isCloudBackend(backend);
    const buildOptions = { backend, contextWindow, isCloudModel, replyPrefix };

    let context: ModelContext;
    try {
      context = contextBuilder.build(state, policy, buildOptions);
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
        signal: AbortSignal.any([getKillAbortSignal(), signal])
      });
      if (signal.aborted) return null;
      if (semantic) {
        llmSummarized = true;
        const enriched = {
          ...initialCompaction.summary,
          mode: "llm" as const,
          semantic
        };
        runStore.update(state.id, { compactionSummary: enriched });
        const refreshed = runStore.require(state.id);
        context = contextBuilder.build(refreshed, policy, buildOptions);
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
        threadSummaryRepository.saveSummary({
          id: crypto.randomUUID(),
          threadId: state.threadId,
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

    if (signal.aborted) return null;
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

    if (signal.aborted) return null;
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
    const state = runStore.require(runId);
    const managed = state.activeSkillId === SELF_MANAGEMENT;
    await this.finishRun(state, "completed");
    if (!managed && state.status === "completed") this.recordEpisodeIfWorthy(state, finalText);
  }

  /** Commit the terminal event before releasing this thread for its next execution. */
  private async finishRun(state: RunState, status: "completed" | "failed", error?: string) {
    const signal = this.runAborts.get(state.id)?.signal;
    await this.completeSkill(state, status);
    if (signal?.aborted || runStore.get(state.id) !== state) return;
    await this.emit(state, `run.${status}`, {
      status, error, duration_ms: Math.max(0, Date.now() - state.counters.startedAt)
    }, "system", state.rootEventId, {
      persist: () => runRepository.updateRunStatus(state.id, status),
      apply: () => {
        this.runAborts.delete(state.id);
        runStore.update(state.id, { status, error, executingToolCallId: undefined });
      }
    });
  }

  private recordEpisodeIfWorthy(state: RunState, finalText: string): void {
    // Minimal-write principle: only write episodic summary when tools were executed
    if (state.counters.toolCalls === 0) return;
    const userText = state.messages.findLast((m) => m.role === "user" && !m.directImage)?.content?.trim() ?? "";
    if (!userText || !finalText.trim()) return;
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
      const episodeSummary = `任务「${userText.slice(0, 80)}」使用工具 [${toolsUsed.join(", ")}] 完成${cleanFinal ? `：${cleanFinal}` : ""}`;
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

  private failRun(runId: string, error: string): Promise<void> {
    return this.finishRun(runStore.require(runId), "failed", error);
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
