import type { ContentPart, PrivacyMode } from "../events/protocol";
import {
  messageRepository,
  runRepository,
  runSummaryRepository,
  toolCallRepository
} from "../database/repository";
import { normalizeCompactionSummary } from "./compactor";
import {
  DEFAULT_BUDGETS,
  createDefaultCounters,
  newId,
  type AgentMessage,
  type Observation,
  type RunBudgets,
  type RunState,
  type RunStatus,
  type ToolCallRequest
} from "./state";

export interface CreateRunInput {
  runId?: string;
  threadId?: string;
  userId?: string;
  deviceId?: string;
  remote?: boolean;
  input: ContentPart[];
  privacyMode?: PrivacyMode;
  modelId?: string;
  title?: string;
  contextWindow?: number;
  enableLlmCompaction?: boolean;
  budgets?: Partial<RunBudgets>;
}

export class RunStore {
  private runs = new Map<string, RunState>();

  create(input: CreateRunInput): RunState {
    const now = Date.now();
    const id = input.runId ?? newId("run");
    const text =
      input.input.find((p): p is { type: "text"; text: string } => p.type === "text")?.text ??
      "";
    let title = input.title;
    if (!title) {
      title = text.trim();
      if (title.length > 30) title = title.substring(0, 28) + "...";
    }

    let existing = this.runs.get(id);
    if (!existing && input.runId) {
      existing = this.hydrateFromDb(id) ?? undefined;
    }
    if (existing) {
      // Continue conversation on existing run
      const userMsg: AgentMessage = {
        id: newId("msg"),
        role: "user",
        content: text,
        createdAt: now
      };
      existing.messages.push(userMsg);
      existing.input = input.input;
      existing.status = "running";
      existing.updatedAt = now;
      existing.error = undefined;
      existing.pendingApprovalId = undefined;
      existing.pendingToolCall = undefined;
      if (input.modelId !== undefined) existing.modelId = input.modelId;
      if (input.contextWindow !== undefined) existing.contextWindow = input.contextWindow;
      if (input.enableLlmCompaction !== undefined) {
        existing.enableLlmCompaction = input.enableLlmCompaction;
      }
      if (input.remote === true) existing.remote = true;
      // Reset step counters and turn trace context for a new user turn but keep history
      existing.counters.steps = 0;
      existing.counters.modelCalls = 0;
      existing.counters.toolCalls = 0;
      existing.counters.startedAt = now;
      existing.traceId = undefined;
      existing.rootEventId = undefined;
      runRepository.createRun(
        id,
        existing.deviceId,
        existing.title ?? id,
        existing.input,
        existing.modelId
      );
      return existing;
    }

    const state: RunState = {
      id,
      threadId: input.threadId ?? newId("thread"),
      userId: input.userId ?? "user_local",
      deviceId: input.deviceId ?? "device_local",
      remote: input.remote === true,
      status: "pending",
      input: input.input,
      messages: text
        ? [
            {
              id: newId("msg"),
              role: "user",
              content: text,
              createdAt: now
            }
          ]
        : [],
      observations: [],
      privacyMode: input.privacyMode ?? "local_only",
      modelId: input.modelId,
      contextWindow: input.contextWindow,
      enableLlmCompaction: input.enableLlmCompaction,
      budgets: { ...DEFAULT_BUDGETS, ...input.budgets },
      counters: createDefaultCounters(now),
      title,
      createdAt: now,
      updatedAt: now
    };

    this.runs.set(id, state);
    runRepository.createRun(id, state.deviceId, title ?? id, input.input, state.modelId);
    return state;
  }

  get(runId: string): RunState | undefined {
    return this.runs.get(runId);
  }

  require(runId: string): RunState {
    const state = this.runs.get(runId);
    if (!state) throw new Error(`Run not found: ${runId}`);
    return state;
  }

  list(): RunState[] {
    return Array.from(this.runs.values()).sort((a, b) => b.createdAt - a.createdAt);
  }

  delete(runId: string): boolean {
    const existed = this.runs.has(runId);
    this.runs.delete(runId);
    return existed;
  }

  update(runId: string, patch: Partial<RunState>): RunState {
    const state = this.require(runId);
    Object.assign(state, patch, { updatedAt: Date.now() });
    this.runs.set(runId, state);
    return state;
  }

  setStatus(runId: string, status: RunStatus, error?: string): RunState {
    const state = this.require(runId);
    state.status = status;
    state.updatedAt = Date.now();
    if (error !== undefined) state.error = error;
    runRepository.updateRunStatus(runId, status);
    return state;
  }

  setModelId(runId: string, modelId?: string): RunState {
    const state = this.require(runId);
    state.modelId = modelId;
    state.updatedAt = Date.now();
    runRepository.updateRunModel(runId, modelId);
    return state;
  }

  addMessage(runId: string, message: AgentMessage): void {
    const state = this.require(runId);
    state.messages.push(message);
    state.updatedAt = Date.now();
  }

  addObservation(runId: string, observation: Observation): void {
    const state = this.require(runId);
    state.observations.push(observation);
    state.updatedAt = Date.now();
  }

  incrementSteps(runId: string): void {
    const state = this.require(runId);
    state.counters.steps += 1;
    state.updatedAt = Date.now();
  }

  incrementModelCalls(runId: string): void {
    const state = this.require(runId);
    state.counters.modelCalls += 1;
    state.updatedAt = Date.now();
  }

  incrementToolCalls(runId: string): void {
    const state = this.require(runId);
    state.counters.toolCalls += 1;
    state.updatedAt = Date.now();
  }

  setWaitingForApproval(
    runId: string,
    approvalId: string,
    toolCall: ToolCallRequest
  ): RunState {
    return this.update(runId, {
      status: "waiting_for_approval",
      pendingApprovalId: approvalId,
      pendingToolCall: toolCall
    });
  }

  clearPendingApproval(runId: string): RunState {
    const state = this.require(runId);
    state.pendingApprovalId = undefined;
    state.pendingToolCall = undefined;
    state.updatedAt = Date.now();
    return state;
  }

  /** Hydrates an existing run from SQLite into memory (eliminates cold-restart amnesia). */
  hydrateFromDb(runId: string): RunState | null {
    const row = runRepository.getRun(runId);
    if (!row) return null;

    const dbMessages = messageRepository.getMessagesForRun(runId);
    const latestSummary = runSummaryRepository.getLatestSummary(runId);
    const summary = normalizeCompactionSummary(latestSummary?.summary);

    // If a compaction summary exists, drop already-compacted messages so context stays lean
    let hydratedMessages = dbMessages;
    if (summary?.compactedUpToMessageId) {
      const idx = dbMessages.findIndex((m) => m.id === summary.compactedUpToMessageId);
      if (idx >= 0) {
        hydratedMessages = dbMessages.slice(idx + 1);
      }
    }

    const status = (row.status as RunStatus) || "completed";
    const approvedToolCall =
      status === "paused" || status === "running"
        ? (toolCallRepository.getApprovedPendingToolCallForRun(runId) ?? undefined)
        : undefined;
    const pendingApproval =
      status === "waiting_for_approval"
        ? toolCallRepository.getPendingApprovalForRun(runId)
        : null;

    const state: RunState = {
      id: row.id,
      threadId: newId("thread"),
      userId: "user_local",
      deviceId: row.deviceId,
      remote: false,
      status,
      input: Array.isArray(row.input) ? row.input : [],
      messages: hydratedMessages,
      observations: [],
      pendingApprovalId: pendingApproval?.approvalId,
      pendingToolCall: pendingApproval?.toolCall,
      approvedToolCall,
      privacyMode: "local_only",
      modelId: row.modelId ?? undefined,
      compactionSummary: summary,
      budgets: { ...DEFAULT_BUDGETS },
      counters: createDefaultCounters(row.createdAt),
      title: row.title ?? undefined,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt
    };

    this.runs.set(runId, state);
    return state;
  }

  /** Hydrate from DB list is UI-only; active loop state is memory-backed. */
  findByApprovalId(approvalId: string): RunState | undefined {
    for (const run of this.runs.values()) {
      if (run.pendingApprovalId === approvalId) return run;
    }
    return undefined;
  }
}

export const runStore = new RunStore();
