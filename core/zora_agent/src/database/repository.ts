import db from "./db";
import { eq, and, gte, asc, desc } from "drizzle-orm";
import { runs, messages, eventLog, auditEvents } from "./schema";
import type { ZoraEvent } from "../events/protocol";

export const runRepository = {
  createRun(id: string, deviceId: string, title: string, input: any) {
    const now = Date.now();
    db.insert(runs).values({
      id,
      deviceId,
      status: "running",
      title,
      inputJson: JSON.stringify(input),
      createdAt: now,
      updatedAt: now
    }).run();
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

  getRuns() {
    const rows = db.select().from(runs).orderBy(desc(runs.createdAt)).all();
    return rows.map(r => ({
      id: r.id,
      deviceId: r.deviceId,
      status: r.status,
      title: r.title,
      input: JSON.parse(r.inputJson),
      createdAt: r.createdAt,
      updatedAt: r.updatedAt
    }));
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
    }).run();
  }
};

export const eventRepository = {
  addEvent(event: ZoraEvent) {
    db.insert(eventLog).values({
      id: event.event_id,
      runId: event.run_id || "",
      seq: event.seq,
      type: event.type,
      source: event.source,
      scope: event.scope,
      payloadJson: JSON.stringify(event.payload),
      createdAt: event.created_at
    }).run();
  },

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
      schema_version: "zora.event.v1",
      event_id: r.id,
      type: r.type,
      run_id: r.runId || undefined,
      seq: r.seq,
      created_at: r.createdAt,
      source: r.source,
      scope: r.scope,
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
  }
};
