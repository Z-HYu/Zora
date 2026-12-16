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
import { offloadLargeToolOutput } from "./artifacts";
import { checkBudgets } from "./budgets";
import { contextBuilder, type ModelContext } from "./context";
import type { ModelMessage } from "../models/types";
import type { ZoraEvent, ZoraEventType } from "../events/protocol";
import type { EventBus } from "./events";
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
  type Observation,
  type RunState,
  type ToolCallRequest
} from "./state";

export interface RunnerOptions {
  events: EventBus;
  /** Artificial pacing between events for UI (ms). 0 in tests. */
  eventDelayMs?: number;
}

function truncate(value: unknown, max = 4000): string {
  const text = typeof value === "string" ? value : JSON.stringify(value, null, 2);
  if (text.length <= max) return text;
  return text.slice(0, max) + "…[truncated]";
}

class RunPausedError extends Error {}

export class AgentRunner {
  private eventDelayMs: number;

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
    parentEventId?: string
  ): Promise<ZoraEvent> {
    const latest = runStore.get(state.id) ?? state;
    const evt = await this.events.publish(type, payload, {
      runId: latest.id,
      threadId: latest.threadId,
      source,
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
    const state = runStore.setStatus(runId, "cancelled");
    return state;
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
      await this.emit(state, "run.cancelled", { status: "cancelled" }, "system");
      return;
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
        await this.emit(state, "message.started", { message_id: lastUser.id, role: "user" });
        await this.emit(state, "message.delta", {
          message_id: lastUser.id,
          role: "user",
          delta: lastUser.content
        });
        await this.emit(state, "message.completed", { message_id: lastUser.id, role: "user" });
        messageRepository.addMessage(lastUser.id, runId, "user", { text: lastUser.content });
      }
    } else {
      await this.emit(state, "run.status_changed", { status: "running" }, "system");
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
      await this.emit(state, "run.cancelled", { status: "cancelled" }, "system");
      return;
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
      await this.rejectTool(runId, toolCall, "kill_switch_engaged");
      return true;
    }

    if (decision === "denied") {
      await this.rejectTool(runId, toolCall, "tool_denied");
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

  private async rejectTool(
    runId: string,
    toolCall: ToolCallRequest,
    error: string,
    extra: Record<string, unknown> = {}
  ): Promise<void> {
    const state = runStore.require(runId);
    const errPayload = { error, ...extra };
    toolCallRepository.completeToolCall(toolCall.id, errPayload, "failed");
    await this.emit(
      state,
      "tool.failed",
      { tool_call_id: toolCall.id, result: errPayload },
      "tool"
    );
    const obs: Observation = {
      id: newId("obs"),
      kind: error === "tool_denied" ? "tool_denied" : "tool_failed",
      toolCallId: toolCall.id,
      toolName: toolCall.toolName,
      summary: error,
      data: errPayload,
      createdAt: Date.now()
    };
    runStore.addObservation(runId, obs);
    const toolMsgId = newId("msg");
    runStore.addMessage(runId, {
      id: toolMsgId,
      role: "tool",
      content: `ERROR: ${error}`,
      toolCallId: toolCall.id,
      toolName: toolCall.toolName,
      createdAt: Date.now()
    });
    messageRepository.addMessage(toolMsgId, runId, "tool", {
      text: `ERROR: ${error}`,
      tool_call_id: toolCall.id
    });
  }

  private async executeToolAndRecord(runId: string, toolCall: ToolCallRequest): Promise<void> {
    const state = runStore.require(runId);
    const toolStart = Date.now();
    const toolStartEvt = await this.emit(
      state,
      "tool.started",
      { tool_call_id: toolCall.id, tool_name: toolCall.toolName },
      "tool"
    );

    if (isKillSwitchEngaged()) {
      await this.rejectTool(runId, toolCall, "kill_switch_engaged", {
        alreadyStarted: true
      });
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
      await this.rejectTool(runId, toolCall, "tool_denied", {
        alreadyStarted: true
      });
      return;
    }

    const dispatch = await dispatchTool(toolCall, {
      timeoutMs: state.budgets.toolTimeoutMs,
      signal: getKillAbortSignal()
    });
    const toolDurationMs = Math.max(0, Date.now() - toolStart);

    if (dispatch.ok) {
      toolCallRepository.completeToolCall(toolCall.id, dispatch.result, "completed");
      await this.emit(
        state,
        "tool.completed",
        {
          tool_call_id: toolCall.id,
          tool_name: toolCall.toolName,
          duration_ms: toolDurationMs,
          result: dispatch.result
        },
        "tool",
        toolStartEvt.event_id
      );
      const offload = offloadLargeToolOutput(
        runId,
        toolCall.id,
        toolCall.toolName,
        dispatch.result
      );
      const summary = offload.offloaded ? offload.summary : truncate(dispatch.result);
      const obs: Observation = {
        id: newId("obs"),
        kind: "tool_result",
        toolCallId: toolCall.id,
        toolName: toolCall.toolName,
        summary,
        data: offload.offloaded
          ? { offloaded: true, path: offload.artifactRelPath, lines: offload.totalLines }
          : dispatch.result,
        createdAt: Date.now()
      };
      runStore.addObservation(runId, obs);
      const toolMsgId = newId("msg");
      runStore.addMessage(runId, {
        id: toolMsgId,
        role: "tool",
        content: summary,
        toolCallId: toolCall.id,
        toolName: toolCall.toolName,
        createdAt: Date.now()
      });
      messageRepository.addMessage(toolMsgId, runId, "tool", {
        text: summary,
        tool_call_id: toolCall.id,
        tool_name: toolCall.toolName
      });
    } else {
      const errPayload = { error: dispatch.error, timedOut: dispatch.timedOut };
      toolCallRepository.completeToolCall(toolCall.id, errPayload, "failed");
      await this.emit(
        state,
        "tool.failed",
        {
          tool_call_id: toolCall.id,
          tool_name: toolCall.toolName,
          duration_ms: toolDurationMs,
          result: errPayload
        },
        "tool",
        toolStartEvt.event_id
      );
      const obs: Observation = {
        id: newId("obs"),
        kind: "tool_failed",
        toolCallId: toolCall.id,
        toolName: toolCall.toolName,
        summary: dispatch.error ?? "Tool failed",
        data: errPayload,
        createdAt: Date.now()
      };
      runStore.addObservation(runId, obs);
      const toolMsgId = newId("msg");
      runStore.addMessage(runId, {
        id: toolMsgId,
        role: "tool",
        content: `ERROR: ${dispatch.error}`,
        toolCallId: toolCall.id,
        toolName: toolCall.toolName,
        createdAt: Date.now()
      });
      messageRepository.addMessage(toolMsgId, runId, "tool", {
        text: `ERROR: ${dispatch.error}`,
        tool_call_id: toolCall.id
      });
    }
  }

  async resolveApproval(approvalId: string, decision: "approved" | "denied"): Promise<void> {
    const state = runStore.findByApprovalId(approvalId);
    if (!state) {
      throw new Error(`No active run found for approval_id: ${approvalId}`);
    }
    const runId = state.id;
    const toolCall = state.pendingToolCall;
    if (!toolCall) {
      throw new Error(`No pending tool call for approval ${approvalId}`);
    }

    approvalRepository.resolveApproval(approvalId, decision);
    await this.emit(
      state,
      "approval.resolved",
      { approval_id: approvalId, decision },
      "system"
    );

    if (decision === "approved") {
      runStore.clearPendingApproval(runId);
      runStore.setStatus(runId, "running");
      await this.executeToolAndRecord(runId, toolCall);
      await this.executeRun(runId);
      return;
    }

    // Denied
    toolCallRepository.completeToolCall(
      toolCall.id,
      { error: "User denied execution." },
      "denied"
    );
    await this.emit(
      state,
      "tool.denied",
      {
        tool_call_id: toolCall.id,
        reason: "User denied execution permission."
      },
      "system"
    );

    const obs: Observation = {
      id: newId("obs"),
      kind: "user_denied",
      toolCallId: toolCall.id,
      toolName: toolCall.toolName,
      summary: "User denied tool execution",
      createdAt: Date.now()
    };
    runStore.addObservation(runId, obs);
    runStore.addMessage(runId, {
      id: newId("msg"),
      role: "tool",
      content: "ERROR: User denied execution permission.",
      toolCallId: toolCall.id,
      toolName: toolCall.toolName,
      createdAt: Date.now()
    });

    runStore.clearPendingApproval(runId);
    // Continue loop so model can respond to denial
    runStore.setStatus(runId, "running");
    await this.executeRun(runId);
  }

  private async assembleContextWithTelemetry(
    state: RunState,
    policy: InferencePolicy,
    simple: boolean
  ): Promise<ModelContext> {
    const backend = modelRouter.getBackend(state.modelId);
    const contextWindow =
      state.contextWindow ?? modelRouter.getContextWindow(state.modelId);
    const isCloudModel = modelRouter.isCloudBackend(backend);

    const context = simple
      ? contextBuilder.buildSimple(state, policy, { contextWindow, isCloudModel })
      : contextBuilder.build(state, policy, { contextWindow, isCloudModel });

    const { budget } = context;

    if (budget.compaction.compacted) {
      if (budget.compaction.summary) {
        runStore.update(state.id, { compactionSummary: budget.compaction.summary });
        runSummaryRepository.saveSummary({
          id: newId("sum"),
          runId: state.id,
          summary: budget.compaction.summary,
          compactedUpToMessageId: budget.compaction.summary.compactedUpToMessageId,
          messageCount: budget.compaction.summary.messageCount,
          beforeTokens: budget.compaction.beforeTokens,
          afterTokens: budget.compaction.afterTokens
        });
      }
      await this.emit(
        state,
        "context.compacted",
        {
          strategy: budget.compaction.strategy,
          before_tokens: budget.compaction.beforeTokens,
          after_tokens: budget.compaction.afterTokens,
          dropped_messages: budget.compaction.droppedCount
        },
        "system"
      );
      logger.info("context", `Context compacted for run=${state.id}`, {
        strategy: budget.compaction.strategy,
        beforeTokens: budget.compaction.beforeTokens,
        afterTokens: budget.compaction.afterTokens,
        droppedMessages: budget.compaction.droppedCount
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
