import { afterEach, describe, expect, test } from "bun:test";
import { RunStore } from "../src/agent/run/store";
import { initDatabase, sqlite } from "../src/database/db";
import {
  approvalRepository,
  auditRepository,
  eventRepository,
  messageRepository,
  runRepository,
  skillRepository,
  threadRepository,
  threadSummaryRepository,
  toolCallRepository
} from "../src/database/repository";
import { createZoraEvent } from "../src/events/protocol";

describe("thread persistence", () => {
  const threadIds: string[] = [];

  function createThread() {
    const id = crypto.randomUUID();
    threadIds.push(id);
    return threadRepository.createThread(id, "A conversation").id;
  }

  function createRun(threadId: string) {
    const id = crypto.randomUUID();
    runRepository.createRun(id, threadId, "device_local", [{ type: "text", text: "hello" }], "model");
    return id;
  }

  afterEach(() => {
    for (const id of threadIds.splice(0)) threadRepository.deleteThread(id);
  });

  test("a thread survives reinitialization and owns separate, immutable run identities", () => {
    const threadId = createThread();
    const first = createRun(threadId);
    expect(threadRepository.getThread(threadId)?.activeRunId).toBe(first);
    expect(runRepository.getRun(first)?.status).toBe("pending");
    expect(() => createRun(threadId)).toThrow();
    for (const status of ["running", "paused", "waiting_for_approval", "waiting_for_user_input"] as const) {
      runRepository.updateRunStatus(first, status);
      expect(() => createRun(threadId)).toThrow();
    }
    runRepository.updateRunStatus(first, "completed");
    expect(threadRepository.getThread(threadId)?.activeRunId).toBeNull();
    expect(() => runRepository.createRun(first, threadId, "device_local", [])).toThrow();
    const second = createRun(threadId);
    const other = createRun(createThread());
    sqlite.run("UPDATE runs SET started_at = 0 WHERE id = ?", [second]);
    threadRepository.renameThread(threadId, "Renamed");
    initDatabase();
    expect(threadRepository.getThreads().find(t => t.id === threadId)).toMatchObject({
      title: "Renamed", modelId: "model", activeRunId: second, latestRunId: second, latestRunSeq: 2
    });
    expect(runRepository.getRuns(threadId).map(r => [r.id, r.runSeq])).toEqual([[second, 2], [first, 1]]);
    expect(runRepository.getRun(other)?.runSeq).toBe(1);
    expect(runRepository.getRun(first)).toMatchObject({
      status: "completed",
      completedAt: expect.any(Number),
      input: [{ type: "text", text: "hello" }]
    });
    expect(runRepository.getRun(second)?.completedAt).toBeNull();
    expect(runRepository.getActiveRuns().map(r => r.id)).toEqual(expect.arrayContaining([second, other]));
  });

  test("run positions are positive, unique per thread and allocated in the creation transaction", () => {
    const threadId = createThread();
    const first = createRun(threadId);
    runRepository.updateRunStatus(first, "completed");
    expect(() => sqlite.transaction(() => {
      expect(runRepository.createRun(crypto.randomUUID(), threadId, "device_local", [])).toBe(2);
      throw new Error("aborted");
    }).immediate()).toThrow("aborted");
    const second = createRun(threadId);
    for (const invalid of [0, -1, 1, 2.5]) {
      expect(() => sqlite.run("UPDATE runs SET run_seq = ? WHERE id = ?", [invalid, second])).toThrow();
    }
    expect(runRepository.getRun(second)?.runSeq).toBe(2);
    runRepository.updateRunStatus(second, "failed");
    expect(runRepository.getRun(createRun(threadId))?.runSeq).toBe(3);
  });

  test("a late turn cannot implicitly recreate a deleted conversation", () => {
    const threadId = createThread();
    const previous = createRun(threadId);
    runRepository.updateRunStatus(previous, "completed");
    const queued = { threadId, runId: crypto.randomUUID(), input: [{ type: "text" as const, text: "late" }] };
    expect(threadRepository.deleteThread(threadId)).toBe(true);
    initDatabase();

    const store = new RunStore();
    expect(() => store.create(queued)).toThrow("THREAD_DELETED");
    expect(() => threadRepository.createThread(threadId, "reuse")).toThrow("THREAD_DELETED");
    expect(store.get(queued.runId)).toBeUndefined();
    expect(threadRepository.getThread(threadId)).toBeNull();
    expect(runRepository.getRuns(threadId)).toEqual([]);
    expect(eventRepository.getEventsForRun(queued.runId)).toEqual([]);

    const fresh = crypto.randomUUID();
    threadIds.push(fresh);
    expect(threadRepository.deleteThread(fresh)).toBe(false);
    expect(store.create({ ...queued, threadId: fresh }).runSeq).toBe(1);
  });

  test("message pages use an exclusive thread-local cursor across turns", () => {
    const threadId = createThread();
    const first = createRun(threadId);
    const other = createRun(createThread());
    const ids = Array.from({ length: 4 }, () => crypto.randomUUID());
    messageRepository.addMessage(ids[0]!, first, "user", { text: "one" });
    messageRepository.addMessage(ids[1]!, other, "user", { text: "another thread" });
    runRepository.updateRunStatus(first, "completed");
    const second = createRun(threadId);
    messageRepository.addMessage(ids[3]!, second, "user", { text: "three" });
    // An out-of-order write still belongs to the first turn.
    messageRepository.addMessage(ids[2]!, first, "assistant", { text: "two" });
    const newest = messageRepository.pageForThread(threadId, 2);
    expect(newest.messages.map(m => m.id)).toEqual(ids.slice(2));
    expect(newest.messages.map(m => m.runSeq)).toEqual([1, 2]);
    expect(messageRepository.pageForThread(threadId, 2, ids[3]).messages.map(m => m.id))
      .toEqual([ids[0]!, ids[2]!]);
    expect(newest.hasMore).toBe(true);
    expect(newest.nextBeforeId).toBe(ids[2]!);
    const older = messageRepository.pageForThread(threadId, 2, newest.nextBeforeId!);
    expect(older.messages.map(m => m.id)).toEqual([ids[0]!]);
    expect(older.hasMore).toBe(false);
    expect(older.nextBeforeId).toBeNull();
    expect(() => messageRepository.pageForThread(threadId, 2, ids[1]!)).toThrow("INVALID_MESSAGE_CURSOR");
    expect(messageRepository.getMessagesForThread(threadId).map(m => m.content)).toEqual(["one", "two", "three"]);
    expect(messageRepository.getMessagesForRun(first).map(m => m.content)).toEqual(["one", "two"]);
  });

  test("event sequence starts at one for every run, with duplicate rejection and scoped replay", () => {
    const threadId = createThread();
    for (let i = 0; i < 2; i++) {
      const runId = createRun(threadId);
      const runSeq = i + 1;
      const start = createZoraEvent("run.started", 1, {}, { runId, threadId, runSeq, traceId: "trace" });
      const end = createZoraEvent("run.completed", 2, {}, { runId, threadId, runSeq });
      expect(threadRepository.getThread(threadId)?.latestEventSeq).toBe(0);
      expect(eventRepository.getNextPosition(runId)).toEqual({ threadId, runSeq, seq: 1 });
      eventRepository.addEvent(start);
      eventRepository.addEvent(end);
      expect(threadRepository.getThread(threadId)?.latestEventSeq).toBe(2);
      expect(() => eventRepository.addEvent({ ...end, event_id: crypto.randomUUID() })).toThrow();
      expect(eventRepository.getNextPosition(runId)).toEqual({ threadId, runSeq, seq: 3 });
      expect(eventRepository.getRunStart(runId)).toEqual({ event_id: start.event_id, trace_id: "trace" });
      expect(eventRepository.getEventsForRun(runId, 2)).toEqual([end]);
      runRepository.updateRunStatus(runId, "completed");
    }
  });

  test("foreign keys reject mismatched owners and cascade deletion through the whole thread", () => {
    const threadId = createThread();
    const runId = createRun(threadId);
    const otherThread = createThread();
    const otherRun = createRun(otherThread);
    const messageId = crypto.randomUUID();
    const callId = crypto.randomUUID();
    const approvalId = crypto.randomUUID();
    messageRepository.addMessage(messageId, runId, "assistant", { text: "checking" });
    const start = createZoraEvent("run.started", 1, {}, { runId, threadId });
    const summary = {
      id: crypto.randomUUID(),
      threadId,
      compactedUpToMessageId: messageId,
      summary: { text: "summary" },
      messageCount: 1,
      beforeTokens: 20,
      afterTokens: 10
    };
    expect(() => createRun(crypto.randomUUID())).toThrow();
    expect(() => eventRepository.addEvent({ ...start, thread_id: otherThread })).toThrow();
    expect(() => threadSummaryRepository.saveSummary({ ...summary, threadId: otherThread })).toThrow();
    expect(() => toolCallRepository.addToolCall(callId, otherRun, messageId, "read", {}, "low")).toThrow();
    toolCallRepository.addToolCall(callId, runId, messageId, "read", {}, "low");
    expect(() => approvalRepository.addApproval(approvalId, otherRun, callId, "review", {})).toThrow();
    approvalRepository.addApproval(approvalId, runId, callId, "review", {});
    eventRepository.addEvent(start);
    threadSummaryRepository.saveSummary(summary);
    skillRepository.addSkillActivation(crypto.randomUUID(), "skill", runId, 100);
    expect(threadSummaryRepository.getLatestSummary(threadId)).toMatchObject(summary);
    expect(approvalRepository.getPendingApprovals().find(a => a.id === approvalId)?.threadId).toBe(threadId);
    expect(threadRepository.deleteThread(threadId)).toBe(true);
    expect(threadRepository.deleteThread(threadId)).toBe(false);
    expect(runRepository.getRun(otherRun)).toBeTruthy();
    expect(runRepository.getRun(runId)).toBeNull();
    expect(threadSummaryRepository.getLatestSummary(threadId)).toBeNull();
    for (const table of ["messages", "event_log", "tool_calls", "approvals", "skill_activations"]) {
      expect(sqlite.query(`SELECT id FROM ${table} WHERE run_id = ?`).all(runId)).toEqual([]);
    }
    expect(sqlite.query("PRAGMA foreign_key_check").all()).toEqual([]);
  });

  test("a cold restart hydrates the turn's privacy mode and preserves audit metadata", () => {
    const threadId = createThread();
    const run = new RunStore().create({
      threadId,
      input: [{ type: "text", text: "hi" }],
      privacyMode: "allow_cloud"
    });
    auditRepository.addAuditEvent(run.id, "user_local", "run.create", { threadId });
    expect(new RunStore().hydrateFromDb(run.id)?.privacyMode).toBe("allow_cloud");
    expect(auditRepository.listAuditEvents().find(e => e.runId === run.id)?.payload).toEqual({ threadId });
    runRepository.updateRunStatus(run.id, "completed");
    const next = new RunStore().create({
      threadId,
      input: [{ type: "text", text: "another request" }],
      privacyMode: "local_only"
    });
    expect(next.id).not.toBe(run.id);
    expect(runRepository.getRun(next.id)?.privacyMode).toBe("local_only");
    expect(runRepository.getRun(run.id)?.privacyMode).toBe("allow_cloud");
  });
});
