import db, { sqlite } from "./db";
import { eq, and, gte, asc, desc } from "drizzle-orm";
import {
  runs,
  messages,
  eventLog,
  auditEvents,
  toolCalls,
  approvals,
  skills,
  skillActivations,
  runSummaries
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

export const runRepository = {
  createRun(
    id: string,
    deviceId: string,
    title: string,
    input: any,
    modelId?: string,
    privacyMode?: PrivacyMode
  ) {
    const now = Date.now();
    const conflictSet: {
      status: string;
      title: string;
      inputJson: string;
      modelId: string | null;
      privacyMode?: string;
      updatedAt: number;
    } = {
      status: "running",
      title,
      inputJson: JSON.stringify(input),
      modelId: modelId ?? null,
      updatedAt: now
    };
    if (privacyMode !== undefined) {
      conflictSet.privacyMode = privacyMode;
    }
    db.insert(runs).values({
      id,
      deviceId,
      status: "running",
      title,
      inputJson: JSON.stringify(input),
      modelId: modelId ?? null,
      privacyMode: privacyMode ?? "local_only",
      createdAt: now,
      updatedAt: now
    })
    .onConflictDoUpdate({
      target: runs.id,
      set: conflictSet
    })
    .run();
  },

  updateRunStatus(id: string, status: string) {
    db.update(runs)
      .set({
        status,
        updatedAt: Date.now()
      })
      .where(eq(runs.id, id))
      .run();
  },

  updateRunModel(id: string, modelId?: string) {
    db.update(runs)
      .set({ modelId: modelId ?? null, updatedAt: Date.now() })
      .where(eq(runs.id, id))
      .run();
  },

  getRuns() {
    const rows = db.select().from(runs).orderBy(desc(runs.createdAt)).all();
    return rows.map(r => ({
      id: r.id,
      deviceId: r.deviceId,
      status: r.status,
      title: r.title,
      input: JSON.parse(r.inputJson),
      modelId: r.modelId,
      privacyMode: normalizePrivacyMode(r.privacyMode),
      createdAt: r.createdAt,
      updatedAt: r.updatedAt
    }));
  },

  /** Delete run and related rows (messages, events, tools, approvals, skill activations, summaries). */
  deleteRun(id: string): boolean {
    const existing = db.select({ id: runs.id }).from(runs).where(eq(runs.id, id)).all();
    if (existing.length === 0) return false;
    db.delete(messages).where(eq(messages.runId, id)).run();
    db.delete(eventLog).where(eq(eventLog.runId, id)).run();
    db.delete(toolCalls).where(eq(toolCalls.runId, id)).run();
    db.delete(approvals).where(eq(approvals.runId, id)).run();
    db.delete(skillActivations).where(eq(skillActivations.runId, id)).run();
    db.delete(runSummaries).where(eq(runSummaries.runId, id)).run();
    db.delete(runs).where(eq(runs.id, id)).run();
    return true;
  },

  getRun(id: string) {
    const r = db.select().from(runs).where(eq(runs.id, id)).all()[0];
    if (!r) return null;
    return {
      id: r.id,
      deviceId: r.deviceId,
      status: r.status,
      title: r.title,
      input: JSON.parse(r.inputJson),
      modelId: r.modelId,
      privacyMode: normalizePrivacyMode(r.privacyMode),
      createdAt: r.createdAt,
      updatedAt: r.updatedAt
    };
  }
};

export const messageRepository = {
  addMessage(id: string, runId: string, role: string, content: any) {
    db.insert(messages).values({
      id,
      runId,
      role,
      contentJson: JSON.stringify(content),
      createdAt: Date.now()
    })
    .onConflictDoUpdate({
      target: messages.id,
      set: {
        contentJson: JSON.stringify(content),
        createdAt: Date.now()
      }
    })
    .run();
  },

  getMessagesForRun(runId: string) {
    const rows = db
      .select()
      .from(messages)
      .where(eq(messages.runId, runId))
      .orderBy(asc(messages.createdAt))
      .all();
    return rows.map((r) => {
      let parsed: any;
      try {
        parsed = JSON.parse(r.contentJson);
      } catch {
        parsed = { text: r.contentJson };
      }
      const text =
        typeof parsed === "string"
          ? parsed
          : typeof parsed?.text === "string"
            ? parsed.text
            : JSON.stringify(parsed ?? "");
      const toolStatus =
        parsed?.tool_status === "completed" ||
        parsed?.tool_status === "failed" ||
        parsed?.tool_status === "denied"
          ? (parsed.tool_status as "completed" | "failed" | "denied")
          : undefined;
      const attachments = Array.isArray(parsed?.attachments)
        ? (parsed.attachments as import("../agent/state").MessageAttachment[])
        : undefined;
      return {
        id: r.id,
        role: (r.role === "assistant" || r.role === "tool" || r.role === "system"
          ? r.role
          : "user") as "system" | "user" | "assistant" | "tool",
        content: text,
        ...(attachments && attachments.length > 0 ? { attachments } : {}),
        ...(parsed?.direct_image === true ? { directImage: true } : {}),
        toolCallId: typeof parsed?.tool_call_id === "string" ? parsed.tool_call_id : undefined,
        toolName: typeof parsed?.tool_name === "string" ? parsed.tool_name : undefined,
        toolStatus,
        createdAt: r.createdAt
      };
    });
  }
};

export const runSummaryRepository = {
  saveSummary(input: {
    id: string;
    runId: string;
    summary: unknown;
    compactedUpToMessageId?: string;
    messageCount: number;
    beforeTokens: number;
    afterTokens: number;
  }) {
    db.insert(runSummaries)
      .values({
        id: input.id,
        runId: input.runId,
        summaryJson: JSON.stringify(input.summary),
        compactedUpToMessageId: input.compactedUpToMessageId ?? null,
        messageCount: input.messageCount,
        beforeTokens: input.beforeTokens,
        afterTokens: input.afterTokens,
        createdAt: Date.now()
      })
      .run();
  },

  getLatestSummary(runId: string) {
    const row = db
      .select()
      .from(runSummaries)
      .where(eq(runSummaries.runId, runId))
      .orderBy(desc(runSummaries.createdAt))
      .limit(1)
      .all()[0];
    if (!row) return null;
    return {
      id: row.id,
      runId: row.runId,
      summary: JSON.parse(row.summaryJson),
      compactedUpToMessageId: row.compactedUpToMessageId ?? undefined,
      messageCount: row.messageCount,
      beforeTokens: row.beforeTokens,
      afterTokens: row.afterTokens,
      createdAt: row.createdAt
    };
  }
};

export const eventRepository = {
  /**
   * Returns the next candidate sequence number for [runId] (`MAX(seq) + 1`, or
   * `1` when no events are persisted yet).
   */
  getNextSeq(runId: string): number {
    const row = sqlite
      .query<{ next_seq: number }, [string]>(
        "SELECT COALESCE(MAX(seq), 0) + 1 AS next_seq FROM event_log WHERE run_id = ?"
      )
      .get(runId);
    return row?.next_seq ?? 1;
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
      threadId: event.thread_id ?? null,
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
  getEventsForRun(runId: string, fromSeq: number = 0): ZoraEvent[] {
    const rows = db.select()
      .from(eventLog)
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
      run_id: r.runId || undefined,
      ...(r.threadId ? { thread_id: r.threadId } : {}),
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
    const id = `aud_${Math.random().toString(36).substring(2, 15)}`;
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

export const toolCallRepository = {
  addToolCall(id: string, runId: string, toolName: string, input: any, risk: string, skillId?: string, skillActivationId?: string) {
    db.insert(toolCalls).values({
      id,
      runId,
      toolName,
      inputJson: JSON.stringify(input),
      risk,
      status: "requested",
      skillId: skillId || null,
      skillActivationId,
      createdAt: Date.now()
    }).run();
  },
  markToolCallRunning(id: string) {
    db.update(toolCalls)
      .set({ status: "running" })
      .where(eq(toolCalls.id, id))
      .run();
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
  getApprovedPendingToolCallForRun(runId: string) {
    const row = db
      .select({ toolCall: toolCalls })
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
    if (!row) return null;
    let parsedInput: unknown = {};
    try {
      parsedInput = JSON.parse(row.inputJson);
    } catch {
      parsedInput = {};
    }
    return {
      id: row.id,
      runId: row.runId,
      toolName: row.toolName,
      input: parsedInput,
      riskHint:
        row.risk === "low" || row.risk === "medium" || row.risk === "high"
          ? (row.risk as "low" | "medium" | "high")
          : undefined,
      skillId: row.skillId ?? undefined,
      createdAt: row.createdAt
    };
  },
  getPendingApprovalForRun(runId: string) {
    const row = db
      .select({ approval: approvals, toolCall: toolCalls })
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
    let parsedInput: unknown = {};
    try {
      parsedInput = JSON.parse(row.toolCall.inputJson);
    } catch {
      parsedInput = {};
    }
    return {
      approvalId: row.approval.id,
      toolCall: {
        id: row.toolCall.id,
        runId: row.toolCall.runId,
        toolName: row.toolCall.toolName,
        input: parsedInput,
        riskHint:
          row.toolCall.risk === "low" ||
          row.toolCall.risk === "medium" ||
          row.toolCall.risk === "high"
            ? (row.toolCall.risk as "low" | "medium" | "high")
            : undefined,
        skillId: row.toolCall.skillId ?? undefined,
        createdAt: row.toolCall.createdAt
      }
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
    const rows = db.select().from(approvals).where(eq(approvals.status, "pending")).all();
    return rows.map(r => ({
      id: r.id,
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

  completeSkillActivation(id: string, status: "completed" | "failed" | "cancelled") {
    db.update(skillActivations).set({
      status,
      completedAt: Date.now()
    }).where(eq(skillActivations.id, id)).run();
  }
};
