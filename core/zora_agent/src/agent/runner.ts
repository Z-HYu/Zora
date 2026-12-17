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
import { modelRouter } from "../models/router";
import { policyEngine } from "../policies/engine";
import { skillMatcher } from "../skills/matcher";
import { skillRegistry } from "../skills/registry";
import { toolRegistry } from "../tools/registry";
import { dispatchTool } from "../tools/dispatcher";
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
import type { ModelMessage } from "../models/types";
import type { ZoraEvent, ZoraEventType } from "../events/protocol";
import type { EventBus, EventTransition } from "./events";
import { collectModelResult } from "./output_parser";
import { buildInferencePolicy, type InferencePolicy } from "../models/policy";
import {
  classifyFromMessages,
  parseModelRouteJson,
  ROUTE_SYSTEM_PROMPT,
  type RouteResult
} from "./task_router";
import { runStore, type CreateRunInput } from "./store";
import {
  newId,
  type RunState,
  type ToolCallRequest
} from "./state";

export interface RunnerOptions {
  events: EventBus;
  /** Artificial pacing between events for UI (ms). 0 in tests. */
  eventDelayMs?: number;
  /** Optional explicit switch for LLM rolling semantic compaction (default: off unless env/run enables). */
  enableLlmCompaction?: boolean;
}

class RunPausedError extends Error {}

export class AgentRunner {
  private eventDelayMs: number;
  private runAborts = new Map<string, AbortController>();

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
    runStore.delete(runId);
    return runRepository.deleteRun(runId);
  }

  async startRun(runId: string): Promise<void> {
    let state = runStore.require(runId);
    if (!state.traceId) {
      state = runStore.update(runId, { traceId: newId("tr") });
    }
    await this.bootstrapSkill(state);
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

  private async bootstrapSkill(state: RunState): Promise<void> {
    if (state.activeSkillId) return;
    const userText =
      state.messages.filter((m) => m.role === "user").at(-1)?.content ??
      state.input.find((p): p is { type: "text"; text: string } => p.type === "text")?.text ??
      "";
    try {
      const match = skillMatcher.match(userText);
      if (!match) return;
      const loaded = skillRegistry.getSkill(match.skillId);
      if (!loaded) return;
      const skillActivationId = newId("sk_act");
      runStore.update(state.id, {
        activeSkillId: match.skillId,
        skillActivationId
      });
      skillRepository.addSkillActivation(
        skillActivationId,
        match.skillId,
        state.id,
        Math.round(match.score * 100),
        match.reason
      );
      await this.emit(
        state,
        "skill.activated",
        {
          skill_id: match.skillId,
          skill_name: loaded.metadata.name,
          version: loaded.metadata.version,
          match_score: Math.round(match.score * 100),
          reason: match.reason
        },
        "system"
      );
    } catch (err) {
      logger.error("skills", "Skill match failed", {
        runId: state.id,
        error: err instanceof Error ? err.message : String(err)
      });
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

    if (wasPending || state.counters.modelCalls === 0) {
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
        const attachmentPayload =
          lastUser.attachments && lastUser.attachments.length > 0
            ? { attachments: lastUser.attachments }
            : {};
        await this.emit(state, "message.started", {
          message_id: lastUser.id,
          role: "user",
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

    // Route simple → direct answer; complex → ReAct (skip mid-loop resume).
    state = runStore.require(runId);
    const needsRoute =
      state.observations.length === 0 &&
      !state.pendingToolCall &&
      state.status === "running";

    let policy: InferencePolicy | undefined;
    if (needsRoute) {
      const routeStart = Date.now();
      const routeStartEvt = await this.emit(
        state,
        "step.started",
        { step_name: "task_route", step_id: "route" },
        "system"
      );
      let route = classifyFromMessages(state.messages, {
        hasActiveSkill: Boolean(state.activeSkillId),
        hasObservations: state.observations.length > 0
      });
      // R5 L2: gray zone → optional model classifier (thinking off)
      if (route.needsModelRoute) {
        const l2 = await this.classifyTaskWithModel(state);
        if (l2) route = l2;
      }
      const capability = modelRouter.getCapability(state.modelId);
      policy = buildInferencePolicy(route.complexity, capability);
      await this.emit(
        state,
        "step.finished",
        {
          step_name: "task_route",
          step_id: "route",
          complexity: route.complexity,
          source: route.source,
          reason: route.reason,
          thinking: policy.thinking,
          prompt_suppress_thinking: policy.promptSuppressThinking,
          duration_ms: Math.max(0, Date.now() - routeStart)
        },
        "system",
        routeStartEvt.event_id
      );
      logger.info("runner", `route run=${runId} -> ${route.complexity}`, {
        source: route.source,
        reason: route.reason
      });
      if (policy.complexity === "simple") {
        await this.executeDirectAnswer(runId, policy);
        return;
      }
    } else {
      policy = buildInferencePolicy("complex", modelRouter.getCapability(state.modelId));
    }

    while (true) {
      state = runStore.require(runId);

      if (state.status === "cancelled") {
        await this.emit(state, "run.cancelled", { status: "cancelled" }, "system");
        this.completeSkill(state, "failed");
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

      // After first tool, stay complex
      policy = buildInferencePolicy("complex", modelRouter.getCapability(state.modelId));
      const context = await this.assembleContextWithTelemetry(state, policy, false);
      if (!context) return;
      runStore.incrementModelCalls(runId);

      const modelResult = await this.streamAssistant(runId, context.messages, policy);
      if (modelResult.kind === "failed") return;
      if (modelResult.kind === "paused") return;

      if (modelResult.kind === "final") {
        await this.completeRun(runId, modelResult.text);
        return;
      }

      if (modelResult.kind === "tool_call") {
        const shouldContinue = await this.handleToolCall(runId, modelResult.toolCall);
        if (!shouldContinue) return;
        continue;
      }
    }
  }

  /** L2 model route for gray-zone prompts. Falls back to null on failure. */
  private async classifyTaskWithModel(state: RunState): Promise<RouteResult | null> {
    const backend = modelRouter.getBackend(state.modelId);
    // Skip extra model call on mock — L1 default simple is enough for tests/dev.
    if (backend.type === "mock") {
      return null;
    }
    if (!modelRouter.validatePrivacyPolicy(backend, state.privacyMode)) {
      return null;
    }
    const lastUser =
      [...state.messages].reverse().find((m) => m.role === "user")?.content ?? "";
    if (!lastUser.trim()) return null;

    const capability = modelRouter.getCapability(state.modelId);
    const routePolicy = buildInferencePolicy("simple", {
      ...capability,
      supportsDisableThinking: capability.supportsDisableThinking,
      defaultThinking: "off"
    });
    // Force thinking off for router call
    routePolicy.thinking = "off";
    routePolicy.promptSuppressThinking = true;

    try {
      runStore.incrementModelCalls(state.id);
      let text = "";
      const stream = backend.generateStream({
        model: backend.id,
        messages: [
          { role: "system", content: ROUTE_SYSTEM_PROMPT },
          { role: "user", content: lastUser }
        ],
        stream: true,
        policy: routePolicy
      });
      const deadline = Date.now() + 30_000;
      for await (const chunk of stream) {
        if (Date.now() > deadline) break;
        if (chunk.text) text += chunk.text;
      }
      const parsed = parseModelRouteJson(text);
      if (parsed) {
        logger.info("runner", `L2 route -> ${parsed.complexity}`, {
          reason: parsed.reason
        });
      }
      return parsed;
    } catch (err) {
      logger.warn("runner", "L2 model route failed", {
        error: err instanceof Error ? err.message : String(err)
      });
      return null;
    }
  }

  /** Simple path: one-shot answer, no tool loop. */
  private async executeDirectAnswer(
    runId: string,
    policy: InferencePolicy
  ): Promise<void> {
    let state = runStore.require(runId);
    if (state.status === "cancelled") {
      this.runAborts.delete(runId);
      await this.emit(state, "run.cancelled", { status: "cancelled" }, "system");
      return;
    }

    if (!this.runAborts.has(runId)) {
      this.runAborts.set(runId, new AbortController());
    }
    if (state.status === "paused") return;
    const budget = checkBudgets(state);
    if (!budget.ok) {
      await this.failRun(runId, budget.reason ?? "Budget exceeded");
      return;
    }
    const backend = modelRouter.getBackend(state.modelId);
    if (!modelRouter.validatePrivacyPolicy(backend, state.privacyMode)) {
      await this.failRun(
        runId,
        `Security Policy Violation: Cloud model "${backend.name}" is blocked under LocalOnly mode.`
      );
      return;
    }

    runStore.incrementSteps(runId);
    state = runStore.require(runId);
    const context = await this.assembleContextWithTelemetry(state, policy, true);
    if (!context) return;
    runStore.incrementModelCalls(runId);
    const modelResult = await this.streamAssistant(runId, context.messages, policy);
    if (modelResult.kind === "failed") return;
    if (modelResult.kind === "paused") return;

    if (modelResult.kind === "tool_call") {
      // Escalate to ReAct
      const shouldContinue = await this.handleToolCall(runId, modelResult.toolCall);
      if (!shouldContinue) return;
      await this.executeRun(runId);
      return;
    }

    await this.completeRun(runId, modelResult.text);
  }

  private async streamAssistant(
    runId: string,
    messages: ModelMessage[],
    policy: InferencePolicy
  ): Promise<
    | { kind: "final"; text: string }
    | { kind: "tool_call"; toolCall: ToolCallRequest }
    | { kind: "failed" }
    | { kind: "paused" }
  > {
    let state = runStore.require(runId);
    if (state.status === "paused") return { kind: "paused" };
    const backend = modelRouter.getBackend(state.modelId);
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
      const stream = backend.generateStream({
        model: backend.id,
        messages,
        stream: true,
        policy
      });
      const result = await Promise.race([
        collectModelResult(stream, {
          runId,
          messageId: assistantMsgId,
          skillId: state.activeSkillId,
          onReasoningDelta: async (delta) => {
            if (runStore.require(runId).status === "paused") throw new RunPausedError();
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
            if (runStore.require(runId).status === "paused") throw new RunPausedError();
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

      if (runStore.require(runId).status === "paused") {
        return { kind: "paused" };
      }

      const modelDurationMs = Math.max(0, Date.now() - modelStart);
      const ttftMs =
        firstTokenAt !== undefined ? Math.max(0, firstTokenAt - modelStart) : undefined;

      if (result.type === "tool_call") {
        const planText = `Calling tool ${result.toolCall.toolName}…`;
        await this.emit(
          state,
          "message.delta",
          {
            message_id: assistantMsgId,
            role: "assistant",
            delta: planText
          },
          "agent",
          modelSpanId
        );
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
      if (err instanceof RunPausedError || runStore.require(runId).status === "paused") {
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
          error: message
        },
        "model",
        modelSpanId
      );
      await this.failRun(runId, `LLM inference failed: ${message}`);
      return { kind: "failed" };
    }
  }

  private async handleToolCall(runId: string, toolCall: ToolCallRequest): Promise<boolean> {
    let state = runStore.require(runId);
    runStore.incrementToolCalls(runId);
    state = runStore.require(runId);

    if (state.activeSkillId && !toolCall.skillId) {
      toolCall.skillId = state.activeSkillId;
    }

    const tool = toolRegistry.getTool(toolCall.toolName);
    const risk = toolCall.riskHint ?? tool?.risk ?? "medium";

    toolCallRepository.addToolCall(
      toolCall.id,
      runId,
      toolCall.toolName,
      toolCall.input,
      risk,
      toolCall.skillId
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

    if (decision === "requires_approval") {
      const approvalId = newId("appr");
      approvalRepository.addApproval(
        approvalId,
        runId,
        toolCall.id,
        `Agent 计划执行工具 ${toolCall.toolName}`,
        { toolName: toolCall.toolName, risk, ...((preview as object) ?? {}) }
      );
      runStore.setWaitingForApproval(runId, approvalId, toolCall);
      runStore.setStatus(runId, "waiting_for_approval");

      await this.emit(
        state,
        "tool.requested",
        {
          tool_call_id: toolCall.id,
          tool_name: toolCall.toolName,
          risk,
          requires_approval: true,
          skill_id: toolCall.skillId ?? null,
          preview
        },
        "system"
      );
      await this.emit(state, "run.status_changed", { status: "waiting_for_approval" }, "system");
      await this.emit(
        state,
        "approval.requested",
        {
          approval_id: approvalId,
          tool_call_id: toolCall.id,
          risk,
          summary: `Agent 计划执行工具 ${toolCall.toolName}`,
          details: preview
        },
        "system"
      );
      return false;
    }

    // Auto-approved path
    await this.emit(
      state,
      "tool.requested",
      {
        tool_call_id: toolCall.id,
        tool_name: toolCall.toolName,
        risk,
        requires_approval: false,
        skill_id: toolCall.skillId ?? null,
        preview
      },
      "system"
    );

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
      if (state.status === "cancelled") {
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

    const tool = toolRegistry.getTool(toolCall.toolName);
    const risk = toolCall.riskHint ?? tool?.risk ?? "medium";
    const decision = policyEngine.evaluate(
      toolCall.toolName,
      risk,
      state.privacyMode,
      { remote: state.remote }
    );
    if (decision === "denied") {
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
      dispatch = await dispatchTool(toolCall, {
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
    simple: boolean
  ): Promise<ModelContext | null> {
    const backend = modelRouter.getBackend(state.modelId);
    const contextWindow =
      state.contextWindow ?? modelRouter.getContextWindow(state.modelId);
    const isCloudModel = modelRouter.isCloudBackend(backend);

    let context: ModelContext;
    try {
      context = simple
        ? contextBuilder.buildSimple(state, policy, { contextWindow, isCloudModel })
        : contextBuilder.build(state, policy, { contextWindow, isCloudModel });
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
        context = simple
          ? contextBuilder.buildSimple(refreshed, policy, { contextWindow, isCloudModel })
          : contextBuilder.build(refreshed, policy, { contextWindow, isCloudModel });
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
    this.completeSkill(state, "completed");
    this.recordEpisodeIfWorthy(state, finalText);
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
    const firstUser = state.messages.find((m) => m.role === "user")?.content?.trim() ?? "";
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
    this.completeSkill(state, "failed");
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

  private completeSkill(state: RunState, status: "completed" | "failed"): void {
    if (state.skillActivationId) {
      skillRepository.completeSkillActivation(state.skillActivationId, status);
    }
  }
}
