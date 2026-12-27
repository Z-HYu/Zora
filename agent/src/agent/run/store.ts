import { currentLocale, normalizeLocale, t, withLocale, type Locale } from "../../i18n/locale";
import path from "path";
import { sqlite } from "../../database/db";
import type { ContentPart, PrivacyMode } from "../../events/protocol";
import {
  eventRepository,
  messageRepository,
  runRepository,
  threadRepository,
  threadSummaryRepository,
  toolCallRepository
} from "../../database/repository";
import { normalizeCompactionSummary, sliceUncompactedMessages } from "../context/compactor";
import {
  DEFAULT_BUDGETS,
  createDefaultCounters,
  type AgentMessage,
  type MessageAttachment,
  type Observation,
  type RunBudgets,
  type RunState,
  type RunStatus,
  type ToolCallRequest
} from "./state";

const IMAGE_MIME_BY_EXT: Record<string, string> = {
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".webp": "image/webp",
  ".gif": "image/gif"
};

function inferMimeFromName(fileName?: string): string | undefined {
  if (!fileName) return undefined;
  const ext = path.extname(fileName.split("?")[0] ?? fileName).toLowerCase();
  return IMAGE_MIME_BY_EXT[ext];
}

export function extractAttachments(parts: ContentPart[]): MessageAttachment[] {
  const result: MessageAttachment[] = [];
  for (const part of parts) {
    if (part.type !== "image" && part.type !== "file") continue;
    const rawPath = "path" in part && typeof part.path === "string" && part.path.trim() ? part.path : undefined;
    const rawUri = "uri" in part && typeof part.uri === "string" && part.uri.trim() ? part.uri : undefined;
    const ref = rawPath ?? rawUri;
    const rawName = "name" in part && typeof part.name === "string" && part.name.trim() ? part.name.trim() : undefined;
    const name = rawName ?? (ref ? path.basename(ref) : part.type === "image" ? t("agent.attachmentImage") : t("agent.attachmentFile"));
    const rawMime = "mime" in part && typeof part.mime === "string" && part.mime.trim() ? part.mime.trim() : undefined;
    const inferredMime = inferMimeFromName(rawPath ?? rawName ?? rawUri);
    const isImage =
      part.type === "image" ||
      Boolean(rawMime?.startsWith("image/")) ||
      Boolean(inferredMime);
    const mime = rawMime ?? inferredMime ?? (isImage ? "image/png" : "application/octet-stream");
    const size = "size" in part && typeof part.size === "number" ? part.size : undefined;
    result.push({
      kind: isImage ? "image" : "file",
      name,
      ...(rawPath ? { path: rawPath } : {}),
      ...(rawUri ? { uri: rawUri } : {}),
      mime,
      ...(size !== undefined ? { size } : {})
    });
  }
  return result;
}

export interface CreateRunInput {
  /** Overrides the calling command's presentation language for this turn. */
  locale?: Locale;
  skillSelection?: RunState["skillSelection"];
  runId?: string;
  threadId?: string;
  userId?: string;
  deviceId?: string;
  remote?: boolean;
  browser?: boolean;
  input: ContentPart[];
  privacyMode?: PrivacyMode;
  modelId?: string;
  contextWindow?: number;
  enableLlmCompaction?: boolean;
  budgets?: Partial<RunBudgets>;
}

/** Owns thread metadata, history pagination and the rolling context boundary. */
export class ThreadStore {
  create = threadRepository.createThread;
  get = threadRepository.getThread;
  list = threadRepository.getThreads;
  rename = threadRepository.renameThread;
  delete = threadRepository.deleteThread;

  /** Reads a page of committed messages immediately before the exclusive cursor. */
  messages(threadId: string, beforeId?: string, limit = 50) {
    return messageRepository.pageForThread(threadId, limit, beforeId);
  }

  /** Returns only the messages not already represented by the thread summary. */
  history(threadId: string) {
    const latest = threadSummaryRepository.getLatestSummary(threadId);
    const compactionSummary = normalizeCompactionSummary(latest?.summary);
    const messages = sliceUncompactedMessages(
      messageRepository.getMessagesForThread(threadId),
      compactionSummary
    );
    return { messages, compactionSummary };
  }
}

export const threadStore = new ThreadStore();

/** Tracks execution state for the current run of each thread. SQLite owns history. */
export class RunStore {
  private readonly runs = new Map<string, RunState>();

  /** Starts a fresh turn. A duplicate run ID or an active sibling rejects the entire write. */
  create(input: CreateRunInput): RunState {
    const locale = input.locale ?? currentLocale();
    return withLocale(locale, () => this.createInLocale(input, locale));
  }

  private createInLocale(input: CreateRunInput, locale: Locale): RunState {
    const id = input.runId ?? crypto.randomUUID();
    const threadId = input.threadId ?? crypto.randomUUID();
    const text = input.input.find(p => p.type === "text")?.text ?? "";
    const attachments = extractAttachments(input.input);
    const title = text.trim() || attachments[0]?.name || "";
    const now = Date.now();
    const state = sqlite.transaction((): RunState => {
      if (runRepository.getRun(id)) throw new Error("RUN_ALREADY_EXISTS");
      const thread = threadStore.get(threadId);
      if (thread?.activeRunId) throw new Error("THREAD_BUSY");
      if (!thread) threadStore.create(threadId, title.length > 30 ? title.substring(0, 28) + "..." : title);

      const deviceId = input.deviceId ?? "device_local";
      const modelId = input.modelId ?? thread?.modelId ?? undefined;
      const privacyMode = input.privacyMode ?? "local_only";
      const runSeq = runRepository.createRun(id, threadId, deviceId, input.input, modelId, privacyMode, locale);
      const history = threadStore.history(threadId);
      if (input.input.length) {
        history.messages.push({
          id: crypto.randomUUID(),
          runId: id,
          threadId,
          role: "user",
          content: text,
          ...(attachments.length > 0 ? { attachments } : {}),
          createdAt: now
        });
      }
      return {
        id,
        threadId,
        runSeq,
        locale,
        userId: input.userId ?? "user_local",
        deviceId,
        remote: input.remote === true,
        browser: input.browser,
        status: "pending",
        input: input.input,
        ...history,
        observations: [],
        skillSelection: input.skillSelection,
        privacyMode,
        modelId,
        contextWindow: input.contextWindow,
        enableLlmCompaction: input.enableLlmCompaction,
        budgets: { ...DEFAULT_BUDGETS, ...input.budgets },
        counters: createDefaultCounters(now),
        createdAt: now,
        updatedAt: now
      };
    }).immediate();
    this.deleteThread(threadId);
    this.runs.set(id, state);
    return state;
  }

  get(runId: string): RunState | undefined {
    return this.runs.get(runId);
  }

  require(runId: string): RunState {
    const state = this.runs.get(runId);
    if (!state) throw new Error(t("replay.runMissing", runId));
    return state;
  }

  /** Evicts a single execution from memory without deleting its history. */
  delete(runId: string): boolean {
    return this.runs.delete(runId);
  }

  /** Evicts runtime state only. The caller owns cancellation and deletion in SQLite. */
  deleteThread(threadId: string): void {
    for (const run of this.runs.values()) {
      if (run.threadId === threadId) this.runs.delete(run.id);
    }
  }

  update(runId: string, patch: Partial<RunState>): RunState {
    const state = this.require(runId);
    const now = Date.now();
    if (patch.status === "running" && (state.status === "paused" || state.status === "waiting_for_approval")) {
      // User wait time does not consume the execution budget.
      state.counters.startedAt += now - Math.max(state.updatedAt, state.counters.startedAt);
    }
    return Object.assign(state, patch, { updatedAt: now });
  }

  setStatus(runId: string, status: RunStatus, error?: string): RunState {
    this.require(runId);
    runRepository.updateRunStatus(runId, status);
    return this.update(runId, { status, error });
  }

  setModelId(runId: string, modelId?: string): RunState {
    const state = this.require(runId);
    runRepository.updateRunModel(runId, modelId);
    state.modelId = modelId;
    state.updatedAt = Date.now();
    return state;
  }

  addMessage(runId: string, message: AgentMessage): void {
    const state = this.require(runId);
    state.messages.push({ ...message, runId, threadId: state.threadId });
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

  /** Restores a persisted execution and its thread context without creating a new turn. */
  hydrateFromDb(runId: string): RunState | null {
    const row = runRepository.getRun(runId);
    if (!row) return null;
    const root = eventRepository.getRunStart(runId);
    const history = threadStore.history(row.threadId);
    // The staged assistant is visible to history readers. The runner supplies
    // it separately for continuation and appends it to model history on finish.
    if (row.status === "paused" || row.status === "running") {
      const open = eventRepository.getOpenAssistantReply(runId);
      if (open) history.messages = history.messages.filter(message => message.id !== open.id);
    }
    const user = history.messages.findLast(m => m.runId === runId && m.role === "user");
    const status = row.status as RunStatus;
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
      threadId: row.threadId,
      runSeq: row.runSeq,
      locale: normalizeLocale(row.locale),
      rootEventId: root?.event_id,
      traceId: root?.trace_id ?? undefined,
      userId: "user_local",
      deviceId: row.deviceId,
      remote: user?.remote === true,
      skillSelection: user?.skillSelection,
      status,
      input: Array.isArray(row.input) ? row.input : [],
      ...history,
      observations: [],
      pendingApprovalId: pendingApproval?.approvalId,
      pendingToolCall: pendingApproval?.toolCall,
      approvedToolCall,
      privacyMode: row.privacyMode ?? "local_only",
      modelId: row.modelId ?? undefined,
      budgets: { ...DEFAULT_BUDGETS },
      counters: createDefaultCounters(),
      createdAt: row.startedAt,
      updatedAt: row.updatedAt
    };

    this.runs.set(runId, state);
    return state;
  }

  /** Returns the active execution currently waiting for this decision. */
  findByApprovalId(approvalId: string): RunState | undefined {
    for (const run of this.runs.values()) {
      if (run.pendingApprovalId === approvalId) return run;
    }
    return undefined;
  }
}

export const runStore = new RunStore();
