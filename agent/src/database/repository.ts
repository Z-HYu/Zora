import type { Locale } from "../i18n/locale";
import { primaryMessage, toAgUi } from "../events/agui";
import { appendFrame, projectRow, restoreStaging } from "./messageFrames";
import type { AgentMessage, AssistantToolCall, RunStatus, ToolCallRequest } from '../agent/run/state';
import type { ToolCallBatch } from '../agent/tool-calling/types';
import type { ModelToolCall } from '../models/types';
import type { SkillSelection } from "../skills/matcher";
import { normalizeLegacyToolName } from "../tools/tool-name";
import db, { sqlite } from "./db";
import { eq, and, gte, asc, count, desc, getTableColumns, inArray, isNotNull, isNull, sql } from 'drizzle-orm';
import {
  activeRunCondition,
  threads,
  runs,
  messages,
  eventLog,
  auditEvents,
  toolCalls,
  approvals,
  skills,
  skillActivations,
  threadSummaries
} from "./schema";
import {
  EventScopeSchema,
  EventSourceSchema,
  ZoraEventTypeSchema,
  type PrivacyMode,
  type ZoraEvent
} from "../events/protocol";

function normalizePrivacyMode(value?: string | null): PrivacyMode {
  if (value === "allow_cloud" || value === "allow_lan" || value === "local_only") {
    return value;
  }
  return "local_only";
}

type ThreadRow = typeof threads.$inferSelect & {
  activeRunId: string | null;
  latestRunId: string | null;
  latestRunSeq: number | null;
  latestEventSeq: number;
  status: string | null;
  modelId: string | null;
};

const threadQuery = `
  SELECT t.id, t.title, t.created_at AS createdAt, t.updated_at AS updatedAt,
         (SELECT id FROM runs WHERE thread_id = t.id AND ${activeRunCondition}) AS activeRunId,
         r.id AS latestRunId, r.run_seq AS latestRunSeq, r.status, r.model_id AS modelId,
         COALESCE((SELECT MAX(seq) FROM event_log WHERE run_id = r.id), 0) AS latestEventSeq
  FROM threads t
  LEFT JOIN runs r ON r.id = (
    SELECT id FROM runs WHERE thread_id = t.id ORDER BY run_seq DESC LIMIT 1
  )
`;

function getThread(id: string) {
  return sqlite.query<ThreadRow, [string]>(threadQuery + " WHERE t.id = ?").get(id);
}

/** Conversation identity, title and activity. Deletion cascades to every turn. */
export const threadRepository = {
  createThread(id: string, title: string) {
    const now = Date.now();
    db.insert(threads).values({ id, title, createdAt: now, updatedAt: now }).run();
    return getThread(id)!;
  },

  getThread,

  getThreads() {
    return sqlite.query<ThreadRow, []>(threadQuery + " ORDER BY t.updated_at DESC, t.rowid DESC").all();
  },

  renameThread(id: string, title: string) {
    db.update(threads).set({ title, updatedAt: Date.now() }).where(eq(threads.id, id)).run();
    return getThread(id);
  },

  deleteThread(id: string): boolean {
    return !!db.delete(threads).where(eq(threads.id, id)).returning({ id: threads.id }).get();
  }
};

function decodeRun({ inputJson, ...row }: typeof runs.$inferSelect) {
  return {
    ...row,
    input: JSON.parse(inputJson),
    privacyMode: normalizePrivacyMode(row.privacyMode)
  };
}

function threadForRun(runId: string) {
  return sql<string>`(SELECT thread_id FROM runs WHERE id = ${runId})`;
}

/** One insert per turn. SQLite rejects reused IDs and concurrent turns in a thread. */
export const runRepository = {
  /** 原子分配本任务在会话中的序号，从 1 开始。自定义工具预算会随任务持久化。 */
  createRun(
    id: string,
    threadId: string,
    deviceId: string,
    input: unknown,
    modelId?: string,
    privacyMode: PrivacyMode = "local_only",
    locale: Locale = 'zh',
    maxToolCalls?: number,
  ): number {
    const now = Date.now();
    return sqlite.transaction(() => {
      const { runSeq } = db.insert(runs).values({
        id,
        threadId,
        runSeq: sql`(SELECT COALESCE(MAX(run_seq), 0) + 1 FROM runs WHERE thread_id = ${threadId})`,
        deviceId,
        status: "pending",
        inputJson: JSON.stringify(input),
        locale,
        modelId: modelId ?? null,
        maxToolCalls,
        privacyMode,
        startedAt: now,
        updatedAt: now
      }).returning({ runSeq: runs.runSeq }).get();
      db.update(threads).set({ updatedAt: now }).where(eq(threads.id, threadId)).run();
      return runSeq;
    }).immediate();
  },

  /** 终态提交时一并清空原生调用元数据。启动时取消任务可用 `touchThread: false` 保持会话排序。 */
  updateRunStatus(id: string, status: RunStatus, options: { touchThread?: boolean } = {}) {
    const now = Date.now();
    const done = status === "completed" || status === "failed" || status === "cancelled";
    sqlite.transaction(() => {
      db.update(runs)
        .set({ status, completedAt: done ? now : null, updatedAt: now })
        .where(eq(runs.id, id))
        .run();
      if (done) {
        // 未派发的调用不能在任务结束后恢复；已经执行但落库失败的 running 状态需保留。
        db.update(toolCalls).set({ status: 'cancelled', completedAt: now })
          .where(and(eq(toolCalls.runId, id), inArray(toolCalls.status, ['queued', 'requested']))).run();
        db.update(approvals).set({ status: 'cancelled', resolvedAt: now })
          .where(and(eq(approvals.runId, id), eq(approvals.status, 'pending'))).run();
        db.update(toolCalls).set({ nativeCallJson: null })
          .where(and(eq(toolCalls.runId, id), isNotNull(toolCalls.nativeCallJson))).run();
      }
      if (options.touchThread !== false) {
        db.update(threads).set({ updatedAt: now }).where(eq(threads.id, threadForRun(id))).run();
      }
    })();
  },

  updateRunModel(id: string, modelId?: string) {
    db.update(runs)
      .set({ modelId: modelId ?? null, updatedAt: Date.now() })
      .where(eq(runs.id, id))
      .run();
  },

  getRuns(threadId: string) {
    return db.select().from(runs).where(eq(runs.threadId, threadId))
      .orderBy(desc(runs.runSeq)).all().map(decodeRun);
  },

  getActiveRuns() {
    return db.select().from(runs).where(sql.raw(activeRunCondition)).all().map(decodeRun);
  },

  getRun(id: string) {
    const row = db.select().from(runs).where(eq(runs.id, id)).get();
    return row ? decodeRun(row) : null;
  },

  deleteRun(id: string): boolean {
    return !!db.delete(runs).where(eq(runs.id, id)).returning({ id: runs.id }).get();
  }
};

type StoredMessage = AgentMessage & {
  threadId: string;
  runId: string;
  remote?: boolean;
  skillSelection?: SkillSelection;
  privacyMode?: PrivacyMode;
};

type HistoryRow = typeof messages.$inferSelect & { terminal: string | null; runStatus: string };

function materialize<T extends HistoryRow>(row: T): T {
  if (["completed", "cancelled", "failed"].includes(row.runStatus)) return row;
  return { ...row, contentJson: JSON.stringify(projectRow(row)) };
}

function decodeMessage(row: HistoryRow): StoredMessage[] {
  const [primary] = JSON.parse(row.contentJson);
  if (!primary) return [];
  const content = primary.metadata ?? {};
  const calls: AssistantToolCall[] = primary.toolCalls?.map((item: { id: string; function: { name: string } }) => ({
    id: item.id, toolName: normalizeLegacyToolName(item.function.name),
  })) ?? [];
  const single = calls.length === 1 ? calls[0] : undefined;
  const toolName = single?.toolName ?? content.tool_name;
  const interrupted = row.terminal && JSON.parse(row.terminal).interrupted_message_id === row.id;
  return [{
    id: row.id,
    threadId: row.threadId,
    runId: row.runId,
    role: row.role as AgentMessage["role"],
    content: primary.content ?? "",
    ...(interrupted && { status: "interrupted" as const }),
    attachments: content.attachments,
    // Both paths isolate render inputs. Only direct_image is a user-selected retry command.
    directImage: content.direct_image ?? content.model_image,
    ...(calls.length > 1
      ? { toolCalls: calls }
      : {
          toolCallId: primary.toolCallId ?? single?.id ?? content.tool_call_id,
          toolName: toolName && normalizeLegacyToolName(toolName),
        }),
    toolStatus: content.tool_status,
    remote: content.remote,
    skillSelection: content.skill_selection,
    privacyMode: content.privacy_mode,
    createdAt: row.createdAt
  }];
}

const messageRowId = sql<number>`${messages}.rowid`;

function threadMessages() {
  return db.select({ ...getTableColumns(messages), runSeq: runs.runSeq, runStatus: runs.status,
    terminal: sql<string | null>`(SELECT CASE WHEN type IN ('run.completed','run.failed','run.cancelled')
      THEN json_set(payload_json, '$.created_at', created_at) END FROM event_log
      WHERE run_id = ${runs.id} ORDER BY seq DESC LIMIT 1)`
  })
    .from(messages).innerJoin(runs, eq(messages.runId, runs.id));
}

/** Order committed messages by turn, then by append order within that turn. */
export const messageRepository = {
  addMessage(
    id: string,
    runId: string,
    role: AgentMessage["role"],
    content: { text: string } & Record<string, unknown>
  ) {
    db.insert(messages).values({
      id,
      runId,
      threadId: threadForRun(runId),
      role,
      contentJson: JSON.stringify([primaryMessage(id, role, content)]),
      updatedAt: Date.now(),
      createdAt: Date.now()
    }).run();
  },

  /**
   * Mark a model-selected render in the route event's transaction. Later chat turns
   * must exclude its original prompt and references, even after a process restart.
   * Reject a missing or differently owned user message before image dispatch.
   */
  markDirectImage(id: string, runId: string): void {
    const row = db.update(messages).set({
      contentJson: sql`json_set(${messages.contentJson}, '$[0].metadata.model_image', json('true'))`,
      updatedAt: Date.now()
    }).where(and(eq(messages.id, id), eq(messages.runId, runId), eq(messages.role, "user")))
      .returning({ id: messages.id }).get();
    if (!row) throw new Error("Invalid image request owner");
  },

  getMessagesForThread(threadId: string) {
    return threadMessages().where(eq(runs.threadId, threadId))
      .orderBy(asc(runs.runSeq), asc(messageRowId)).all().map(materialize).flatMap(decodeMessage);
  },

  getMessagesForRun(runId: string) {
    return threadMessages().where(eq(messages.runId, runId))
      .orderBy(asc(messageRowId)).all().map(materialize).flatMap(decodeMessage);
  },

  /** Returns the newest page before an exclusive, thread-local message ID in chronological order. */
  pageForThread(threadId: string, limit: number, beforeId?: string) {
    const cursor = beforeId === undefined ? undefined : db.select({ runSeq: runs.runSeq, rowId: messageRowId })
      .from(messages).innerJoin(runs, eq(messages.runId, runs.id))
      .where(and(eq(messages.threadId, threadId), eq(messages.id, beforeId))).get();
    if (beforeId !== undefined && !cursor) throw new Error("INVALID_MESSAGE_CURSOR");
    const rows = threadMessages()
      .where(and(eq(runs.threadId, threadId),
        cursor && sql`(${runs.runSeq}, ${messageRowId}) < (${cursor.runSeq}, ${cursor.rowId})`))
      .orderBy(desc(runs.runSeq), desc(messageRowId)).limit(limit + 1).all();
    const hasMore = rows.length > limit;
    if (hasMore) rows.pop();
    rows.reverse();
    return { messages: rows.map(materialize), hasMore, nextBeforeId: hasMore ? rows[0]!.id : null };
  }
};

/** The compaction boundary applies to the thread across successive turns. */
export const threadSummaryRepository = {
  saveSummary(input: {
    id: string;
    threadId: string;
    summary: unknown;
    compactedUpToMessageId?: string;
    messageCount: number;
    beforeTokens: number;
    afterTokens: number;
  }) {
    db.insert(threadSummaries).values({
      ...input,
      summary: JSON.stringify(input.summary),
      createdAt: Date.now()
    }).run();
  },

  getLatestSummary(threadId: string) {
    const row = db.select().from(threadSummaries)
      .where(eq(threadSummaries.threadId, threadId))
      .orderBy(desc(threadSummaries.createdAt), desc(sql`rowid`))
      .limit(1).get();
    if (!row) return null;
    return {
      ...row,
      summary: JSON.parse(row.summary),
      compactedUpToMessageId: row.compactedUpToMessageId ?? undefined
    };
  }
};

export const eventRepository = {
  /** Append a validated wire frame and its original journal record in the caller's transaction. */
  append(event: ZoraEvent, frame = toAgUi(event), encoded = JSON.stringify(frame)) {
    if (!sqlite.inTransaction) throw new Error("Event persistence requires a transaction");
    appendFrame(event, frame, encoded, () => eventRepository.getEventsForRun(event.run_id!));
    eventRepository.addEvent(event);
  },

  /** Old databases and interrupted writes may have journal entries without a staged projection. */
  recoverFrames(runId: string) {
    sqlite.transaction(() => {
      const { seq } = eventRepository.getNextPosition(runId);
      restoreStaging(runId, seq - 1, () => eventRepository.getEventsForRun(runId));
    }).immediate();
  },

  /** 并发工具按各自的调用 ID 跟踪活动，取消时关闭所有尚未收到终态更新的工具卡片。 */
  openToolSurfaces(runId: string): string[] {
    const rows = db.select({
      type: eventLog.type,
      id: sql<string>`json_extract(${eventLog.payloadJson}, '$.tool_call_id')`,
    }).from(eventLog)
      .where(and(eq(eventLog.runId, runId), inArray(eventLog.type, ["activity.snapshot", "activity.delta"])))
      .orderBy(asc(eventLog.seq)).all();
    const open = new Set<string>();
    for (const row of rows) {
      if (row.type === 'activity.snapshot') open.add(row.id);
      else open.delete(row.id);
    }
    return [...open];
  },

  /** 兼容单工具调用方，返回最近打开且仍未结束的活动。 */
  openToolSurface(runId: string): string | undefined {
    return eventRepository.openToolSurfaces(runId).at(-1);
  },

  /** Read the last committed task decision without loading the complete token stream. */
  getTaskRoute(runId: string): Record<string, unknown> | undefined {
    const row = sqlite.query<{ payload: string }, [string]>(`
      SELECT payload_json AS payload FROM event_log
      WHERE run_id = ? AND type = 'step.finished' AND json_extract(payload_json, '$.step_name') = 'task_route'
      ORDER BY seq DESC LIMIT 1
    `).get(runId);
    return row ? JSON.parse(row.payload) : undefined;
  },

  /** Return the current visible assistant prefix, excluding reasoning and tool instructions. */
  getOpenAssistantReply(runId: string) {
    const boundary = sqlite.query<{ seq: number; type: string; payload: string }, [string]>(`
      SELECT seq, type, payload_json AS payload FROM event_log
      WHERE run_id = ? AND type IN ('message.started', 'message.completed')
      ORDER BY seq DESC LIMIT 1
    `).get(runId);
    if (boundary?.type !== "message.started") return;
    const { role, message_id: id } = JSON.parse(boundary.payload);
    if (role !== "assistant" || typeof id !== "string") return;

    // Use the committed display stream, excluding reasoning and raw tool protocol.
    const deltas = sqlite.query<{ payload: string }, [string, number]>(`
      SELECT payload_json AS payload FROM event_log
      WHERE run_id = ? AND seq > ? AND type = 'message.delta' ORDER BY seq
    `).iterate(runId, boundary.seq);
    const chunks: string[] = [];
    for (const row of deltas) {
      const part = JSON.parse(row.payload);
      if (part.role === "assistant" && part.message_id === id && typeof part.delta === "string") {
        chunks.push(part.delta);
      }
    }
    return { id, text: chunks.join("") };
  },

  /** Returns the persisted root identities for resuming a paused execution. */
  getRunStart(runId: string) {
    return sqlite.query<{ event_id: string; trace_id: string | null }, [string]>(
      "SELECT id AS event_id, trace_id FROM event_log WHERE run_id = ? AND seq = 1 AND type = 'run.started'"
    ).get(runId);
  },

  /** Read the run owner and next event position in the caller's write transaction. */
  getNextPosition(runId: string) {
    const row = sqlite.query<{ threadId: string; runSeq: number; seq: number }, [string]>(`
      SELECT thread_id AS threadId, run_seq AS runSeq,
             (SELECT COALESCE(MAX(seq), 0) + 1 FROM event_log WHERE run_id = runs.id) AS seq
      FROM runs WHERE id = ?
    `).get(runId);
    if (!row) throw new Error("RUN_NOT_FOUND");
    return row;
  },

  /**
   * Inserts a persisted run event into `event_log`.
   *
   * Rejects blank `run_id` values or non-positive/non-integer `seq` values so
   * management frames (`seq = 0`) never enter persisted run history.
   */
  addEvent(event: ZoraEvent) {
    if (typeof event.run_id !== "string" || event.run_id.trim().length === 0) {
      throw new Error("Persisted event requires a non-empty run_id");
    }
    if (!Number.isSafeInteger(event.seq) || event.seq < 1) {
      throw new Error(`Persisted event requires integer seq >= 1 (received ${event.seq})`);
    }
    db.insert(eventLog).values({
      id: event.event_id,
      runId: event.run_id,
      threadId: event.thread_id ?? threadForRun(event.run_id),
      seq: event.seq,
      type: event.type,
      source: event.source,
      scope: event.scope,
      traceId: event.trace_id ?? null,
      parentEventId: event.parent_event_id ?? null,
      payloadJson: JSON.stringify(event.payload),
      createdAt: event.created_at
    }).run();
  },

  /** Reads persisted events for [runId] with `seq >= fromSeq`, ordered ascending. */
  getEventsForRun(runId: string, fromSeq: number = 1): ZoraEvent[] {
    const rows = db.select({ ...getTableColumns(eventLog), runSeq: runs.runSeq })
      .from(eventLog)
      .innerJoin(runs, eq(eventLog.runId, runs.id))
      .where(
        and(
          eq(eventLog.runId, runId),
          gte(eventLog.seq, fromSeq)
        )
      )
      .orderBy(asc(eventLog.seq))
      .all();

    return rows.map(r => ({
      schema_version: "zora.event.v1" as const,
      event_id: r.id,
      type: ZoraEventTypeSchema.parse(r.type),
      run_id: r.runId,
      run_seq: r.runSeq,
      thread_id: r.threadId,
      seq: r.seq,
      created_at: r.createdAt,
      source: EventSourceSchema.parse(r.source),
      scope: EventScopeSchema.parse(r.scope),
      trace_id: r.traceId ?? undefined,
      parent_event_id: r.parentEventId ?? undefined,
      payload: JSON.parse(r.payloadJson)
    }));
  }
};

export const auditRepository = {
  addAuditEvent(runId: string | undefined, actorId: string | undefined, eventType: string, payload: any) {
    const id = crypto.randomUUID();
    db.insert(auditEvents).values({
      id,
      runId: runId || null,
      actorId: actorId || null,
      eventType,
      payloadJson: JSON.stringify(payload),
      createdAt: Date.now()
    }).run();
  },

  listAuditEvents(opts: { since?: number; until?: number; limit?: number } = {}) {
    const rows = db
      .select()
      .from(auditEvents)
      .orderBy(desc(auditEvents.createdAt))
      .all();
    const since = opts.since ?? 0;
    const until = opts.until ?? Number.MAX_SAFE_INTEGER;
    const limited = rows.filter(
      (r) => r.createdAt >= since && r.createdAt <= until
    );
    const sliced =
      typeof opts.limit === "number" ? limited.slice(0, opts.limit) : limited;
    return sliced.map((r) => ({
      id: r.id,
      runId: r.runId,
      actorId: r.actorId,
      eventType: r.eventType,
      payload: JSON.parse(r.payloadJson),
      createdAt: r.createdAt
    }));
  }
};

// 恢复队列和审批时仅取执行所需字段，不把模型的签名和推理内容交给工具。
const executionColumns = {
  id: toolCalls.id,
  runId: toolCalls.runId,
  messageId: toolCalls.messageId,
  toolName: toolCalls.toolName,
  inputJson: toolCalls.inputJson,
  risk: toolCalls.risk,
  skillId: toolCalls.skillId,
  createdAt: toolCalls.createdAt,
};

/** 恢复执行所需的信息。保留旧版工具名映射，不能将损坏的参数当作空对象执行。 */
function decodeToolRequest(
  row: Pick<typeof toolCalls.$inferSelect, keyof typeof executionColumns>,
): ToolCallRequest {
  return {
    id: row.id,
    runId: row.runId,
    toolName: normalizeLegacyToolName(row.toolName),
    input: JSON.parse(row.inputJson),
    riskHint: row.risk === 'low' || row.risk === 'medium' || row.risk === 'high' ? row.risk : undefined,
    skillId: row.skillId ?? undefined,
    createdAt: row.createdAt,
  };
}

export const toolCallRepository = {
  /** 模型声明的调用从 queued 开始。未传入序号的本地调用直接随请求事件写入。 */
  addToolCall(
    id: string, runId: string, messageId: string, toolName: string, input: unknown,
    risk: string, skillId?: string, skillActivationId?: string, nativeCall?: ModelToolCall,
    callIndex?: number,
  ) {
    db.insert(toolCalls).values({
      id,
      runId,
      messageId,
      callIndex: callIndex ?? 0,
      toolName,
      inputJson: JSON.stringify(input),
      nativeCallJson: nativeCall?.sourceModelId ? JSON.stringify({
        sourceModelId: nativeCall.sourceModelId,
        sourceModelKey: nativeCall.sourceModelKey,
        id: nativeCall.id,
        thoughtSignature: nativeCall.thoughtSignature,
        thinkingBlocks: nativeCall.thinkingBlocks,
        reasoningContent: nativeCall.reasoningContent,
      }) : null,
      risk,
      status: callIndex === undefined ? 'requested' : 'queued',
      skillId: skillId || null,
      skillActivationId,
      createdAt: Date.now()
    }).run();
  },
  /** 在 tool.requested 的事务里调用。已经发布、执行或取消的请求不能再次进入队列。 */
  markRequested(id: string): boolean {
    return !!db.update(toolCalls).set({ status: 'requested' })
      .where(and(eq(toolCalls.id, id), eq(toolCalls.status, 'queued')))
      .returning({ id: toolCalls.id }).get();
  },
  /** 队列、审批和已结束的调用均占用本轮工具预算。 */
  countForRun(runId: string): number {
    return db.select({ total: count() }).from(toolCalls).where(eq(toolCalls.runId, runId)).get()!.total;
  },
  /** 只恢复最近一条助手消息中尚未执行的请求。进入审批的调用由审批记录独立恢复。 */
  getPendingBatch(runId: string): ToolCallBatch | undefined {
    const rows = db.select({ ...executionColumns, status: toolCalls.status })
      .from(toolCalls)
      .leftJoin(approvals, eq(approvals.toolCallId, toolCalls.id))
      .where(and(
        eq(toolCalls.runId, runId),
        eq(toolCalls.messageId, sql`(SELECT id FROM messages WHERE run_id = ${runId}
          AND role = 'assistant' ORDER BY rowid DESC LIMIT 1)`),
        inArray(toolCalls.status, ['queued', 'requested']),
        isNull(approvals.id),
      ))
      .orderBy(asc(toolCalls.callIndex)).all();
    const first = rows[0];
    if (!first) return;

    // 监听器可能在请求或参数帧提交后立即暂停，恢复时不能重复追加参数。
    const progress = new Map<string, ToolCallRequest['argumentsState']>();
    if (rows.some((row) => row.status === 'requested')) {
      const frames = db.select({
        id: sql<string>`json_extract(${eventLog.payloadJson}, '$.tool_call_id')`,
        type: eventLog.type,
      }).from(eventLog).where(and(
        eq(eventLog.runId, runId), inArray(eventLog.type, ['tool.args_delta', 'tool.arguments_completed']),
      )).orderBy(asc(eventLog.seq)).all();
      for (const frame of frames) {
        progress.set(frame.id, frame.type === 'tool.arguments_completed' ? 'completed' : 'sent');
      }
    }
    return {
      assistantMessageId: first.messageId,
      calls: rows.map((row) => ({
        ...decodeToolRequest(row),
        requested: row.status === 'requested',
        argumentsState: progress.get(row.id),
      })),
    };
  },
  /** 按消息与本地调用 ID 恢复已发布部分，再补齐尚未发布的队列。私有回传字段仅供本轮续写。 */
  restoreNativeCalls(runId: string, modelId: string | null, history: AgentMessage[]) {
    const rows = db.select({
      id: toolCalls.id, messageId: toolCalls.messageId, name: toolCalls.toolName, status: toolCalls.status,
      input: toolCalls.inputJson, metadata: toolCalls.nativeCallJson,
    }).from(toolCalls).where(eq(toolCalls.runId, runId)).orderBy(asc(toolCalls.callIndex)).all();
    const groups = Map.groupBy(rows, (row) => row.messageId);
    for (const message of history) {
      if (message.runId !== runId || message.role !== 'assistant') continue;
      const group = groups.get(message.id);
      if (!group) continue;
      const published = message.toolCalls ?? (message.toolCallId
        ? [{ id: message.toolCallId, toolName: message.toolName }]
        : []);
      if (published.some((item) => !group.some((row) =>
        row.id === item.id && normalizeLegacyToolName(row.name) === item.toolName))) continue;
      if (group.some((row) => row.status !== 'queued' && !published.some((item) => item.id === row.id))) continue;

      const restored = group.map((row): AssistantToolCall => {
        const item: AssistantToolCall = { id: row.id, toolName: normalizeLegacyToolName(row.name) };
        if (!row.metadata) return item;
        try {
          const metadata: Omit<ModelToolCall, 'name' | 'arguments'> = JSON.parse(row.metadata);
          if (metadata.sourceModelId && (!modelId || metadata.sourceModelId === modelId)) {
            item.nativeCall = { ...metadata, name: item.toolName, arguments: JSON.parse(row.input) };
          }
        } catch {
          // 私有字段损坏时仍可按普通消息恢复。
        }
        return item;
      });
      if (restored.length === 1) {
        const item = restored[0]!;
        message.toolCallId = item.id;
        message.toolName = item.toolName;
        message.nativeCall = item.nativeCall;
      } else {
        message.toolCalls = restored;
        delete message.toolCallId;
        delete message.toolName;
        delete message.nativeCall;
      }
    }
  },
  /** 终止待调度、待审批和执行中的调用，不覆盖已持久化的结果。 */
  cancelOpenForRun(runId: string) {
    db.update(toolCalls).set({ status: "cancelled", completedAt: Date.now() })
      .where(and(eq(toolCalls.runId, runId), inArray(toolCalls.status, ['queued', 'requested', 'running'])))
      .run();
  },
  /** 只有尚未执行的请求可以取得执行权。重复派发不得覆盖终态或再次执行副作用。 */
  markToolCallRunning(id: string) {
    const started = db.update(toolCalls).set({ status: 'running' })
      .where(and(eq(toolCalls.id, id), eq(toolCalls.status, 'requested')))
      .returning({ id: toolCalls.id }).get();
    if (!started) throw new Error('Invalid tool call transition');
  },
  completeToolCall(
    id: string,
    output: any,
    status: "completed" | "failed" | "denied" | "cancelled"
  ) {
    db.update(toolCalls).set({
      outputJson: JSON.stringify(output),
      status,
      completedAt: Date.now()
    }).where(eq(toolCalls.id, id)).run();
  },
  /** 恢复暂停前已获批准且尚未开始执行的最后一次请求，避免重复执行已有结果的工具。 */
  getApprovedPendingToolCallForRun(runId: string) {
    const row = db
      .select({ toolCall: executionColumns })
      .from(toolCalls)
      .innerJoin(approvals, eq(toolCalls.id, approvals.toolCallId))
      .where(
        and(
          eq(toolCalls.runId, runId),
          eq(toolCalls.status, "requested"),
          eq(approvals.status, "approved")
        )
      )
      .orderBy(desc(toolCalls.createdAt))
      .limit(1)
      .all()[0]?.toolCall;
    return row ? { ...decodeToolRequest(row), messageId: row.messageId } : null;
  },
  /** 查询本轮最新的待审批请求，供审批命令校验和执行恢复使用。 */
  getPendingApprovalForRun(runId: string) {
    const row = db
      .select({ approval: approvals, toolCall: executionColumns })
      .from(approvals)
      .innerJoin(toolCalls, eq(approvals.toolCallId, toolCalls.id))
      .where(
        and(
          eq(approvals.runId, runId),
          eq(approvals.status, "pending"),
          eq(toolCalls.status, "requested")
        )
      )
      .orderBy(desc(approvals.createdAt))
      .limit(1)
      .all()[0];
    if (!row) return null;
    return {
      approvalId: row.approval.id,
      toolCall: { ...decodeToolRequest(row.toolCall), messageId: row.toolCall.messageId },
    };
  }
};

export const approvalRepository = {
  addApproval(id: string, runId: string, toolCallId: string, summary: string, details: any) {
    db.insert(approvals).values({
      id,
      runId,
      toolCallId,
      summary,
      detailsJson: JSON.stringify(details),
      status: "pending",
      createdAt: Date.now()
    }).run();
  },
  resolveApproval(id: string, status: "approved" | "denied" | "cancelled") {
    db.update(approvals).set({
      status,
      resolvedAt: Date.now()
    }).where(eq(approvals.id, id)).run();
  },
  getPendingApprovals() {
    const rows = db.select({ approval: approvals, threadId: runs.threadId }).from(approvals)
      .innerJoin(runs, eq(approvals.runId, runs.id)).where(eq(approvals.status, "pending")).all();
    return rows.map(({ approval: r, threadId }) => ({
      id: r.id,
      threadId,
      runId: r.runId,
      toolCallId: r.toolCallId,
      summary: r.summary,
      details: JSON.parse(r.detailsJson),
      status: r.status,
      createdAt: r.createdAt,
      resolvedAt: r.resolvedAt
    }));
  }
};

export const skillRepository = {
  upsertSkill(id: string, name: string, version: string, description: string, path: string, metadataJson: string) {
    const now = Date.now();
    // Try to see if it exists
    const existing = db.select().from(skills).where(eq(skills.id, id)).all();
    if (existing.length > 0) {
      db.update(skills)
        .set({
          name,
          version,
          description,
          path,
          metadataJson,
          updatedAt: now
        })
        .where(eq(skills.id, id))
        .run();
    } else {
      db.insert(skills).values({
        id,
        name,
        version,
        description,
        path,
        enabled: 1, // enabled by default
        metadataJson,
        installedAt: now,
        updatedAt: now
      }).run();
    }
  },

  setEnabled(id: string, enabled: boolean) {
    db.update(skills)
      .set({
        enabled: enabled ? 1 : 0,
        updatedAt: Date.now()
      })
      .where(eq(skills.id, id))
      .run();
  },

  getSkills() {
    return db.select().from(skills).all();
  },

  getSkill(id: string) {
    const rows = db.select().from(skills).where(eq(skills.id, id)).all();
    return rows[0] || null;
  },

  addSkillActivation(id: string, skillId: string, runId: string, matchScore: number, reason?: string, details?: { traceId?: string; digest: string; version: string; selection: string }) {
    db.insert(skillActivations).values({
      id,
      skillId,
      runId,
      ...details,
      matchScore,
      reason: reason || null,
      status: "activated",
      createdAt: Date.now()
    }).run();
  },

  /** Finds a persisted activation whose in-memory skill pin may have been lost. */
  getActiveForRun(runId: string) {
    return db.select({ id: skillActivations.id }).from(skillActivations)
      .where(and(eq(skillActivations.runId, runId), eq(skillActivations.status, "activated")))
      .get() ?? null;
  },

  completeSkillActivation(id: string, status: "completed" | "failed" | "cancelled") {
    db.update(skillActivations).set({
      status,
      completedAt: Date.now()
    }).where(eq(skillActivations.id, id)).run();
  }
};
