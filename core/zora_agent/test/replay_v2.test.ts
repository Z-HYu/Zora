import { Database } from "bun:sqlite";
import { afterEach, describe, expect, test } from "bun:test";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { EventBus } from "../src/agent/events";
import { sqlite } from "../src/database/db";
import {
  EventLogMigrationError,
  inspectEventLog,
  migrateEventLog
} from "../src/database/eventLogMigration";
import { eventRepository, runRepository } from "../src/database/repository";
import {
  authorizeWsCommand,
  forgetClientSockets,
  identifySocket,
  noteSocketOpen,
  pairClient,
  resetPairingState,
  resetPresence,
  revokeClient,
  setIdentityDir,
  startPairing
} from "../src/devices";
import {
  EventsReplayResponsePayloadSchema,
  MAX_REPLAY_LIMIT,
  RUNTIME_CAPABILITIES,
  RuntimeCapabilitiesSchema,
  ZoraEventSchema,
  createZoraEvent,
  type ZoraEvent
} from "../src/events/protocol";
import {
  createReplayErrorEvent,
  handleEventsReplay,
  isReplayV2Candidate
} from "../src/events/replay";

function uniqueId(prefix: string): string {
  return `${prefix}_${Date.now()}_${Math.random().toString(36).slice(2, 9)}`;
}

function createRunWithEvents(count: number, prefix = "run_r13"): { runId: string; events: ZoraEvent[] } {
  const runId = uniqueId(prefix);
  runRepository.createRun(runId, "device_local", "Replay V2 Test", []);
  const events: ZoraEvent[] = [];
  for (let seq = 1; seq <= count; seq += 1) {
    const evt = createZoraEvent(
      "message.delta",
      seq,
      { message_id: "m1", delta: `chunk-${seq}` },
      { runId, threadId: `thread_${runId}`, source: "agent", scope: "local" }
    );
    eventRepository.addEvent(evt);
    events.push(evt);
  }
  return { runId, events };
}

function captureReplay(cmd: { command_id: string; payload?: unknown }, scope: "local" | "remote" = "local") {
  const frames: Record<string, unknown>[] = [];
  handleEventsReplay(
    {},
    cmd,
    {
      scope,
      send: (_ws, frame) => {
        frames.push(frame);
      }
    }
  );
  return frames;
}

function createLegacyDb(filePath: string): Database {
  const db = new Database(filePath);
  db.exec(`
    CREATE TABLE runs (
      id TEXT PRIMARY KEY,
      device_id TEXT NOT NULL,
      status TEXT NOT NULL,
      input_json TEXT NOT NULL,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    );
    CREATE TABLE event_log (
      id TEXT PRIMARY KEY,
      run_id TEXT NOT NULL,
      seq INTEGER NOT NULL,
      type TEXT NOT NULL,
      source TEXT NOT NULL,
      scope TEXT NOT NULL,
      trace_id TEXT,
      parent_event_id TEXT,
      payload_json TEXT NOT NULL,
      created_at INTEGER NOT NULL
    );
    CREATE INDEX idx_event_log_run_seq ON event_log(run_id, seq);
    INSERT INTO runs (id, device_id, status, input_json, created_at, updated_at)
    VALUES ('legacy_run', 'local', 'completed', '[]', 1, 1);
  `);
  return db;
}

function insertRawEvent(db: Database, id: string, runId: string, seq: number): void {
  db.run(
    `INSERT INTO event_log (id, run_id, seq, type, source, scope, payload_json, created_at)
     VALUES (?, ?, ?, 'message.delta', 'agent', 'local', '{}', ?)`,
    [id, runId, seq, Date.now()]
  );
}

describe("EventBus atomic sequence guarantees", () => {
  afterEach(() => {
    sqlite.run("DROP TRIGGER IF EXISTS reject_r13_event");
    sqlite.run("DROP TRIGGER IF EXISTS reject_r13_audit");
  });

  test("event_log and audit_events failures roll back atomically without advancing seq", async () => {
    const runId = uniqueId("run_atomic");
    runRepository.createRun(runId, "device_local", "Atomic Test", []);
    const bus = new EventBus();
    const delivered: ZoraEvent[] = [];
    bus.subscribe((evt) => {
      delivered.push(evt);
    });

    const first = await bus.publish("run.started", { status: "running" }, { runId, threadId: "t1" });
    expect(first.seq).toBe(1);
    expect(delivered).toHaveLength(1);

    sqlite.run(`CREATE TEMP TRIGGER reject_r13_event BEFORE INSERT ON event_log
      WHEN NEW.run_id = '${runId}' AND NEW.type = 'message.delta'
      BEGIN SELECT RAISE(ABORT, 'simulated event failure'); END`);
    await expect(
      bus.publish("message.delta", { delta: "lost" }, { runId, threadId: "t1" })
    ).rejects.toThrow("simulated event failure");
    sqlite.run("DROP TRIGGER reject_r13_event");

    expect(delivered).toHaveLength(1);
    expect(eventRepository.getNextSeq(runId)).toBe(2);

    sqlite.run(`CREATE TEMP TRIGGER reject_r13_audit BEFORE INSERT ON audit_events
      WHEN NEW.run_id = '${runId}' AND NEW.event_type = 'tool.completed'
      BEGIN SELECT RAISE(ABORT, 'simulated audit failure'); END`);
    await expect(
      bus.publish("tool.completed", { ok: true }, { runId, threadId: "t1" })
    ).rejects.toThrow("simulated audit failure");
    sqlite.run("DROP TRIGGER reject_r13_audit");

    expect(delivered).toHaveLength(1);
    const committed = await bus.publish("run.completed", { status: "completed" }, { runId, threadId: "t1" });
    expect(committed.seq).toBe(2);
    expect(eventRepository.getEventsForRun(runId).map((e) => e.seq)).toEqual([1, 2]);
    expect(eventRepository.getEventsForRun(runId)[0]?.thread_id).toBe("t1");
  });

  test("persist: false emits seq 0 without touching event_log or advancing persisted seq", async () => {
    const runId = uniqueId("run_ephemeral");
    runRepository.createRun(runId, "device_local", "Ephemeral Test", []);
    const bus = new EventBus();

    const first = await bus.publish("run.started", { status: "running" }, { runId });
    expect(first.seq).toBe(1);

    const ephemeral = await bus.publish(
      "step.started",
      { name: "transient" },
      { runId, persist: false }
    );
    expect(ephemeral.seq).toBe(0);

    const second = await bus.publish("run.completed", { status: "completed" }, { runId });
    expect(second.seq).toBe(2);
    expect(eventRepository.getEventsForRun(runId).map((e) => e.seq)).toEqual([1, 2]);
  });

  test("fresh EventBus resumes at MAX(seq)+1 and clearSeq resets deleted runs", async () => {
    const runId = uniqueId("run_restart");
    runRepository.createRun(runId, "device_local", "Restart Test", []);
    const bus1 = new EventBus();
    expect((await bus1.publish("run.started", {}, { runId })).seq).toBe(1);
    expect((await bus1.publish("message.delta", { delta: "a" }, { runId })).seq).toBe(2);

    const bus2 = new EventBus();
    expect((await bus2.publish("run.completed", {}, { runId })).seq).toBe(3);

    bus2.clearSeq(runId);
    runRepository.deleteRun(runId);
    runRepository.createRun(runId, "device_local", "Restart Test Reused", []);
    expect((await bus2.publish("run.started", {}, { runId })).seq).toBe(1);
  });

  test("unique index rejects duplicate (run_id, seq) inserts and addEvent rejects seq <= 0", () => {
    const runId = uniqueId("run_unique");
    runRepository.createRun(runId, "device_local", "Unique Test", []);
    eventRepository.addEvent(createZoraEvent("run.started", 1, {}, { runId }));

    expect(() =>
      eventRepository.addEvent(createZoraEvent("message.delta", 1, {}, { runId }))
    ).toThrow();
    expect(() =>
      eventRepository.addEvent(createZoraEvent("message.delta", 0, {}, { runId }))
    ).toThrow();
    expect(() =>
      eventRepository.addEvent(createZoraEvent("message.delta", 2, {}, { runId: "" }))
    ).toThrow();
  });
});

describe("migrateEventLog", () => {
  const tempDirs: string[] = [];

  afterEach(() => {
    while (tempDirs.length > 0) {
      const dir = tempDirs.pop()!;
      fs.rmSync(dir, { recursive: true, force: true });
    }
  });

  function makeTempDbPath(name: string): string {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), "zora-event-mig-"));
    tempDirs.push(dir);
    return path.join(dir, name);
  }

  test("backs up clean legacy DB, upgrades to uq_event_log_run_seq, and is idempotent", () => {
    const dbPath = makeTempDbPath("clean.db");
    const db = createLegacyDb(dbPath);
    try {
      insertRawEvent(db, "e1", "legacy_run", 1);
      insertRawEvent(db, "e2", "legacy_run", 2);

      const first = migrateEventLog(db, { dbPath });
      expect(first.alreadyMigrated).toBe(false);
      expect(first.degradedLegacyMode).toBe(false);
      expect(first.backupPath).toBe(`${dbPath}.pre-replay-v2.bak`);
      expect(fs.existsSync(first.backupPath!)).toBe(true);

      const indexes = db
        .query<{ name: string; unique: number }, []>("PRAGMA index_list('event_log')")
        .all();
      expect(indexes.some((i) => i.name === "uq_event_log_run_seq" && i.unique === 1)).toBe(true);
      expect(indexes.some((i) => i.name === "idx_event_log_run_seq")).toBe(false);

      const columns = db
        .query<{ name: string }, []>("PRAGMA table_info('event_log')")
        .all();
      expect(columns.some((c) => c.name === "thread_id")).toBe(true);

      const second = migrateEventLog(db, { dbPath });
      expect(second.alreadyMigrated).toBe(true);
    } finally {
      db.close();
    }
  });

  function hasThreadId(db: Database): boolean {
    return db.query<{ name: string }, []>("PRAGMA table_info(event_log)")
      .all().some((column) => column.name === "thread_id");
  }

  test("restores uncheckpointed WAL data and original schema despite a stale backup", () => {
    const dbPath = makeTempDbPath("wal.db");
    const db = createLegacyDb(dbPath);
    try {
      db.exec("PRAGMA journal_mode = WAL; PRAGMA wal_autocheckpoint = 0;");
      insertRawEvent(db, "wal_event", "legacy_run", 1);
      expect(fs.statSync(dbPath + "-wal").size).toBeGreaterThan(32);
      fs.writeFileSync(dbPath + ".pre-replay-v2.bak", "partial");
      const { backupPath } = migrateEventLog(db, { dbPath });
      const backup = new Database(backupPath!, { readonly: true });
      try {
        expect(backup.query("SELECT id FROM event_log").all()).toEqual([{ id: "wal_event" }]);
        expect(hasThreadId(backup)).toBe(false);
        expect(hasThreadId(db)).toBe(true);
      } finally {
        backup.close();
      }
    } finally {
      db.close();
    }
  });

  test("failed and degraded restarts keep one verified backup until a real upgrade", () => {
    const dbPath = makeTempDbPath("restart.db");
    const backupPath = dbPath + ".pre-replay-v2.bak";
    const db = createLegacyDb(dbPath);
    try {
      insertRawEvent(db, "e1", "legacy_run", 1);
      insertRawEvent(db, "dup", "legacy_run", 1);
      const strict = () => migrateEventLog(db, { dbPath, allowLegacyCorrupted: false });
      expect(strict).toThrow(EventLogMigrationError);
      const first = fs.statSync(backupPath);
      expect(strict).toThrow(EventLogMigrationError);
      expect(fs.statSync(backupPath).ino).toBe(first.ino);

      const degraded = () => migrateEventLog(db, { dbPath, allowLegacyCorrupted: true });
      expect(degraded().backupPath).toBe(backupPath);
      const beforeRestart = fs.statSync(backupPath);
      expect(degraded()).toMatchObject({ degradedLegacyMode: true, backupPath });
      expect(fs.statSync(backupPath).ino).toBe(beforeRestart.ino);
      expect(strict).toThrow(EventLogMigrationError);
      expect(fs.statSync(backupPath).ino).toBe(beforeRestart.ino);

      fs.writeFileSync(backupPath, "partial");
      expect(degraded().backupPath).toBe(backupPath);
      const restored = new Database(backupPath, { readonly: true });
      try {
        expect(inspectEventLog(restored).duplicates).toHaveLength(1);
      } finally {
        restored.close();
      }

      db.run("UPDATE event_log SET seq = 2 WHERE id = 'dup'");
      insertRawEvent(db, "e3", "legacy_run", 3);
      // A failed refresh must leave the last usable recovery point intact.
      const previous = fs.readFileSync(backupPath);
      db.transaction(() => {
        expect(strict).toThrow();
      })();
      expect(fs.readFileSync(backupPath)).toEqual(previous);
      expect(strict().backupPath).toBe(backupPath);
      const latest = new Database(backupPath, { readonly: true });
      try {
        expect(inspectEventLog(latest).totalRows).toBe(3);
        expect(inspectEventLog(latest).duplicates).toHaveLength(0);
      } finally {
        latest.close();
      }
      expect(fs.readdirSync(path.dirname(dbPath)).filter((name) =>
        name.includes(".pre-replay-v2.bak")
      )).toEqual([path.basename(backupPath)]);
    } finally {
      db.close();
    }
  });

  test("aborts on snapshot failure and rolls back columns on index failure", () => {
    const dbPath = makeTempDbPath("rollback.db");
    const db = createLegacyDb(dbPath);
    try {
      insertRawEvent(db, "e1", "legacy_run", 1);
      // SQLite cannot VACUUM inside a transaction.
      db.transaction(() => {
        expect(() => migrateEventLog(db, { dbPath })).toThrow();
        expect(hasThreadId(db)).toBe(false);
        expect(fs.existsSync(dbPath + ".pre-replay-v2.bak")).toBe(false);
      })();

      db.run("CREATE TABLE uq_event_log_run_seq (id TEXT)");
      expect(() => migrateEventLog(db, { dbPath })).toThrow();
      expect(() => migrateEventLog(db, { dbPath })).toThrow();
      expect(fs.readdirSync(path.dirname(dbPath)).filter((name) =>
        name.includes(".pre-replay-v2.bak")
      )).toEqual(["rollback.db.pre-replay-v2.bak"]);
      expect(hasThreadId(db)).toBe(false);
      expect(db.query("PRAGMA index_list(event_log)").all()).toContainEqual(
        expect.objectContaining({ name: "idx_event_log_run_seq" })
      );
    } finally {
      db.close();
    }
  });

  test("preserves backup and gaps without fabricating missing events", () => {
    const dbPath = makeTempDbPath("gap.db");
    const db = createLegacyDb(dbPath);
    try {
      insertRawEvent(db, "e1", "legacy_run", 1);
      insertRawEvent(db, "e2", "legacy_run", 2);
      insertRawEvent(db, "e4", "legacy_run", 4);

      const res = migrateEventLog(db, { dbPath });
      expect(res.degradedLegacyMode).toBe(false);
      expect(res.backupPath).toBe(`${dbPath}.pre-replay-v2.bak`);
      expect(fs.existsSync(res.backupPath!)).toBe(true);
      expect(res.inspection.gaps).toEqual([
        { runId: "legacy_run", minSeq: 1, maxSeq: 4, distinctSeqs: 3 }
      ]);

      const seqs = db
        .query<{ seq: number }, []>("SELECT seq FROM event_log WHERE run_id='legacy_run' ORDER BY seq")
        .all()
        .map((r) => r.seq);
      expect(seqs).toEqual([1, 2, 4]);
    } finally {
      db.close();
    }
  });

  test("rejects duplicates or seq <= 0 by default and allows explicit degraded legacy mode", () => {
    const dupPath = makeTempDbPath("dup.db");
    const dupDb = createLegacyDb(dupPath);
    try {
      insertRawEvent(dupDb, "e1", "legacy_run", 1);
      insertRawEvent(dupDb, "e1b", "legacy_run", 1);

      expect(() => migrateEventLog(dupDb, { dbPath: dupPath })).toThrow(EventLogMigrationError);
      expect(fs.existsSync(`${dupPath}.pre-replay-v2.bak`)).toBe(true);

      expect(hasThreadId(dupDb)).toBe(false);
      const backup = new Database(dupPath + ".pre-replay-v2.bak", { readonly: true });
      try {
        expect(hasThreadId(backup)).toBe(false);
        expect(inspectEventLog(backup).totalRows).toBe(2);
      } finally {
        backup.close();
      }

      const degraded = migrateEventLog(dupDb, {
        dbPath: dupPath,
        allowLegacyCorrupted: true
      });
      expect(hasThreadId(dupDb)).toBe(true);
      expect(degraded.degradedLegacyMode).toBe(true);
      expect(degraded.inspection.duplicates).toEqual([
        { runId: "legacy_run", seq: 1, count: 2 }
      ]);
    } finally {
      dupDb.close();
    }

    const zeroPath = makeTempDbPath("zero.db");
    const zeroDb = createLegacyDb(zeroPath);
    try {
      insertRawEvent(zeroDb, "e0", "legacy_run", 0);
      expect(inspectEventLog(zeroDb).invalidRows).toHaveLength(1);
      expect(() => migrateEventLog(zeroDb, { dbPath: zeroPath })).toThrow(EventLogMigrationError);
    } finally {
      zeroDb.close();
    }
  });
});

describe("handleEventsReplay", () => {
  let identityTmp: string | null = null;

  afterEach(() => {
    resetPresence();
    resetPairingState();
    setIdentityDir(null);
    if (identityTmp && fs.existsSync(identityTmp)) {
      fs.rmSync(identityTmp, { recursive: true, force: true });
    }
    identityTmp = null;
  });

  test("preserves legacy V1 replay compatibility without replay_response", () => {
    const { runId } = createRunWithEvents(3, "run_v1");
    for (const payload of [{ run_id: runId, from_seq: 2 }, { run_id: runId, from_seq: 2, replay_version: 1 }]) {
      const frames = captureReplay({ command_id: "cmd_v1", payload });
      expect(frames.map((f) => f["seq"])).toEqual([2, 3]);
      expect(frames.every((f) => f["is_replay"] === true)).toBe(true);
      expect(frames.some((f) => f["type"] === "events.replay_response")).toBe(false);
    }
  });

  test("handles empty history, caught-up cursor, and unknown or deleted runs", () => {
    const { runId: emptyRun } = createRunWithEvents(0, "run_empty");
    const emptyFrames = captureReplay({
      command_id: "cmd_empty",
      payload: { run_id: emptyRun, from_seq: 1, replay_version: 2 }
    });
    expect(emptyFrames).toHaveLength(1);
    const emptyResp = EventsReplayResponsePayloadSchema.parse(emptyFrames[0]!["payload"]);
    expect(emptyResp).toMatchObject({
      command_id: "cmd_empty",
      run_id: emptyRun,
      from_seq: 1,
      through_seq: 0,
      high_watermark: 0,
      last_returned_seq: null,
      next_from_seq: 1,
      returned_count: 0,
      has_more: false,
      ok: true
    });

    const { runId: doneRun } = createRunWithEvents(3, "run_caughtup");
    const tailFrames = captureReplay({
      command_id: "cmd_tail",
      payload: { run_id: doneRun, from_seq: 4, replay_version: 2 }
    });
    expect(tailFrames).toHaveLength(1);
    expect(EventsReplayResponsePayloadSchema.parse(tailFrames[0]!["payload"])).toMatchObject({
      command_id: "cmd_tail",
      from_seq: 4,
      through_seq: 3,
      high_watermark: 3,
      last_returned_seq: null,
      next_from_seq: 4,
      returned_count: 0,
      has_more: false,
      ok: true
    });

    const missingFrames = captureReplay({
      command_id: "cmd_missing",
      payload: { run_id: "run_does_not_exist", from_seq: 1, replay_version: 2 }
    });
    expect(EventsReplayResponsePayloadSchema.parse(missingFrames[0]!["payload"])).toMatchObject({
      ok: false,
      error: { code: "RUN_NOT_FOUND" }
    });

    runRepository.deleteRun(doneRun);
    const deletedFrames = captureReplay({
      command_id: "cmd_deleted",
      payload: { run_id: doneRun, from_seq: 1, replay_version: 2 }
    });
    expect(EventsReplayResponsePayloadSchema.parse(deletedFrames[0]!["payload"])).toMatchObject({
      ok: false,
      error: { code: "RUN_NOT_FOUND" }
    });
  });

  test("paginates with a fixed watermark while live events append mid-replay", () => {
    const { runId } = createRunWithEvents(5, "run_page");

    const page1 = captureReplay({
      command_id: "cmd_p1",
      payload: { run_id: runId, from_seq: 1, limit: 2, replay_version: 2 }
    });
    expect(page1.slice(0, 2).map((f) => f["seq"])).toEqual([1, 2]);
    expect(page1.slice(0, 2).every((f) => f["is_replay"] === true && f["command_id"] === "cmd_p1")).toBe(true);
    const r1 = EventsReplayResponsePayloadSchema.parse(page1[2]!["payload"]);
    expect(r1).toMatchObject({
      command_id: "cmd_p1",
      from_seq: 1,
      through_seq: 5,
      high_watermark: 5,
      last_returned_seq: 2,
      next_from_seq: 3,
      returned_count: 2,
      has_more: true,
      ok: true
    });

    // Append live events 6 and 7 while the client continues paginating through_seq = 5.
    eventRepository.addEvent(createZoraEvent("message.delta", 6, { delta: "live-6" }, { runId }));
    eventRepository.addEvent(createZoraEvent("message.delta", 7, { delta: "live-7" }, { runId }));

    const page2 = captureReplay({
      command_id: "cmd_p2",
      payload: { run_id: runId, from_seq: 3, through_seq: 5, limit: 2, replay_version: 2 }
    });
    expect(page2.slice(0, 2).map((f) => f["seq"])).toEqual([3, 4]);
    expect(EventsReplayResponsePayloadSchema.parse(page2[2]!["payload"])).toMatchObject({
      command_id: "cmd_p2",
      from_seq: 3,
      through_seq: 5,
      high_watermark: 7,
      last_returned_seq: 4,
      next_from_seq: 5,
      returned_count: 2,
      has_more: true,
      ok: true
    });

    const page3 = captureReplay({
      command_id: "cmd_p3",
      payload: { run_id: runId, from_seq: 5, through_seq: 5, limit: 2, replay_version: 2 }
    });
    expect(page3.slice(0, 1).map((f) => f["seq"])).toEqual([5]);
    expect(EventsReplayResponsePayloadSchema.parse(page3[1]!["payload"])).toMatchObject({
      command_id: "cmd_p3",
      from_seq: 5,
      through_seq: 5,
      high_watermark: 7,
      last_returned_seq: 5,
      next_from_seq: 6,
      returned_count: 1,
      has_more: false,
      ok: true
    });
  });

  test("reports HISTORY_GAP in page, prefix, and duplicate legacy rows without emitting ambiguous seq", () => {
    const gapRun = uniqueId("run_gap");
    runRepository.createRun(gapRun, "device_local", "Gap Test", []);
    for (const seq of [1, 2, 4, 5]) {
      eventRepository.addEvent(createZoraEvent("message.delta", seq, { seq }, { runId: gapRun }));
    }

    const pageGap = captureReplay({
      command_id: "cmd_gap_page",
      payload: { run_id: gapRun, from_seq: 1, limit: 10, replay_version: 2 }
    });
    expect(pageGap.slice(0, 2).map((f) => f["seq"])).toEqual([1, 2]);
    expect(EventsReplayResponsePayloadSchema.parse(pageGap[2]!["payload"])).toMatchObject({
      ok: false,
      returned_count: 2,
      last_returned_seq: 2,
      next_from_seq: 3,
      has_more: false,
      error: { code: "HISTORY_GAP", expected_seq: 3, actual_seq: 4 }
    });

    const prefixGap = captureReplay({
      command_id: "cmd_gap_prefix",
      payload: { run_id: gapRun, from_seq: 4, limit: 10, replay_version: 2 }
    });
    expect(prefixGap).toHaveLength(1);
    expect(EventsReplayResponsePayloadSchema.parse(prefixGap[0]!["payload"])).toMatchObject({
      ok: false,
      returned_count: 0,
      has_more: false,
      error: { code: "HISTORY_GAP", expected_seq: 3, actual_seq: 4 }
    });

    const dupRun = uniqueId("run_dup_legacy");
    runRepository.createRun(dupRun, "device_local", "Duplicate Legacy Test", []);
    sqlite.run("DROP INDEX IF EXISTS uq_event_log_run_seq");
    try {
      insertRawEvent(sqlite, uniqueId("dup_e1"), dupRun, 1);
      insertRawEvent(sqlite, uniqueId("dup_e2a"), dupRun, 2);
      insertRawEvent(sqlite, uniqueId("dup_e2b"), dupRun, 2);
      insertRawEvent(sqlite, uniqueId("dup_e3"), dupRun, 3);

      const dupFrames = captureReplay({
        command_id: "cmd_dup",
        payload: { run_id: dupRun, from_seq: 1, limit: 2, replay_version: 2 }
      });
      expect(dupFrames.slice(0, -1).map((f) => f["seq"])).toEqual([1]);
      expect(EventsReplayResponsePayloadSchema.parse(dupFrames.at(-1)!["payload"])).toMatchObject({
        ok: false,
        returned_count: 1,
        last_returned_seq: 1,
        next_from_seq: 2,
        has_more: false,
        error: { code: "HISTORY_GAP", expected_seq: 2, actual_seq: 2 }
      });
    } finally {
      runRepository.deleteRun(dupRun);
      sqlite.run("CREATE UNIQUE INDEX IF NOT EXISTS uq_event_log_run_seq ON event_log(run_id, seq)");
    }
  });

  test("returns one failure receipt and only the decodable prefix for corrupt history", () => {
    for (const column of ["payload_json", "type"]) {
      const { runId } = createRunWithEvents(3);
      sqlite.run(`UPDATE event_log SET ${column} = ? WHERE run_id = ? AND seq = 2`, ["invalid", runId]);
      for (const fromSeq of [1, 2]) {
        const frames = captureReplay({
          command_id: "cmd_corrupt",
          payload: { run_id: runId, replay_version: 2, from_seq: fromSeq }
        });
        expect(frames.map((frame) => frame["type"])).toEqual(
          fromSeq === 1 ? ["message.delta", "events.replay_response"] : ["events.replay_response"]
        );
        expect(EventsReplayResponsePayloadSchema.parse(frames.at(-1)!["payload"])).toMatchObject({
          command_id: "cmd_corrupt", ok: false, has_more: false,
          returned_count: fromSeq === 1 ? 1 : 0,
          last_returned_seq: fromSeq === 1 ? 1 : null,
          next_from_seq: fromSeq === 1 ? 2 : null,
          error: { code: "HISTORY_GAP", expected_seq: 2, actual_seq: 2 }
        });
      }
    }
  });

  test("validates input bounds, version, cursor ahead, and clamps oversized limit", () => {
    const { runId } = createRunWithEvents(3, "run_validate");

    const checkCode = (payload: Record<string, unknown>, code: string) => {
      const frames = captureReplay({ command_id: "cmd_val", payload });
      expect(frames).toHaveLength(1);
      expect(EventsReplayResponsePayloadSchema.parse(frames[0]!["payload"])).toMatchObject({
        ok: false,
        error: { code }
      });
    };

    checkCode({ run_id: runId, replay_version: 99 }, "UNSUPPORTED_REPLAY_VERSION");
    checkCode({ run_id: "  ", replay_version: 2 }, "INVALID_INPUT");
    checkCode({ run_id: runId, from_seq: 0, replay_version: 2 }, "INVALID_INPUT");
    checkCode({ run_id: runId, from_seq: 1, limit: 0, replay_version: 2 }, "INVALID_INPUT");
    checkCode({ run_id: runId, from_seq: 3, through_seq: 2, replay_version: 2 }, "INVALID_INPUT");
    checkCode({ run_id: runId, from_seq: 2, through_seq: 0, replay_version: 2 }, "INVALID_INPUT");
    checkCode({ run_id: runId, from_seq: 1, through_seq: 4, replay_version: 2 }, "INVALID_INPUT");
    checkCode({ run_id: runId, from_seq: 1, through_seq: 0, replay_version: 2 }, "INVALID_INPUT");
    checkCode({ run_id: runId, from_seq: 5, replay_version: 2 }, "CURSOR_AHEAD");

    const clamped = captureReplay({
      command_id: "cmd_clamp",
      payload: { run_id: runId, from_seq: 1, limit: MAX_REPLAY_LIMIT + 500, replay_version: 2 }
    });
    expect(clamped.slice(0, 3).map((f) => f["seq"])).toEqual([1, 2, 3]);
    expect(EventsReplayResponsePayloadSchema.parse(clamped[3]!["payload"])).toMatchObject({
      ok: true,
      returned_count: 3,
      has_more: false
    });
  });

  test("enforces FORBIDDEN authorization contract for unauthenticated and revoked remote sockets", () => {
    identityTmp = fs.mkdtempSync(path.join(os.tmpdir(), "zora-replay-auth-"));
    setIdentityDir(identityTmp);
    resetPairingState();

    const local = { remoteAddress: "127.0.0.1" };
    const remote = { remoteAddress: "203.0.113.20" };
    noteSocketOpen(local);
    noteSocketOpen(remote);

    expect(authorizeWsCommand(local, "events.replay")).toEqual({ ok: true });
    expect(authorizeWsCommand(remote, "events.replay")).toEqual({
      ok: false,
      error: "not_authenticated"
    });
    expect(isReplayV2Candidate({ run_id: "r1", replay_version: 2 })).toBe(true);
    expect(isReplayV2Candidate({ run_id: "r1", replay_version: 1 })).toBe(false);
    expect(isReplayV2Candidate({ run_id: "r1" })).toBe(false);

    const errEvt = createReplayErrorEvent({
      commandId: "cmd_unauth",
      rawPayload: { run_id: "r1", replay_version: 2 },
      code: "FORBIDDEN",
      message: "not_authenticated",
      scope: "remote"
    });
    expect(EventsReplayResponsePayloadSchema.parse(errEvt.payload)).toMatchObject({
      command_id: "cmd_unauth",
      run_id: "r1",
      ok: false,
      error: { code: "FORBIDDEN" }
    });

    const offer = startPairing();
    pairClient(offer.code, "phone_replay", "Phone");
    identifySocket(remote, { kind: "paired", clientId: "phone_replay" });
    expect(authorizeWsCommand(remote, "events.replay")).toEqual({ ok: true });

    revokeClient("phone_replay");
    forgetClientSockets("phone_replay");
    expect(authorizeWsCommand(remote, "events.replay")).toEqual({
      ok: false,
      error: "not_authenticated"
    });
  });
});

describe("Replay V2 WebSocket and /health E2E", () => {
  let proc: Bun.Subprocess | null = null;
  let tmpHome = "";
  let tmpWs = "";

  afterEach(async () => {
    if (proc && proc.exitCode === null) {
      proc.kill();
      await proc.exited;
    }
    proc = null;
    for (const dir of [tmpHome, tmpWs]) {
      if (dir && fs.existsSync(dir)) {
        fs.rmSync(dir, { recursive: true, force: true });
      }
    }
    tmpHome = "";
    tmpWs = "";
  });

  async function getFreePort(): Promise<number> {
    const srv = Bun.serve({ port: 0, fetch: () => new Response("ok") });
    const port = srv.port!;
    srv.stop(true);
    return port;
  }

  async function waitForHealth(port: number): Promise<Record<string, unknown>> {
    const deadline = Date.now() + 8000;
    while (Date.now() < deadline) {
      try {
        const res = await fetch(`http://127.0.0.1:${port}/health`);
        if (res.ok) return (await res.json()) as Record<string, unknown>;
      } catch {
        // retry
      }
      await Bun.sleep(80);
    }
    throw new Error(`Agent on port ${port} did not become healthy`);
  }

  test("/health, system.capabilities, and paginated V2 replay work over real WebSocket", async () => {
    tmpHome = fs.mkdtempSync(path.join(os.tmpdir(), "zora-r13-home-"));
    tmpWs = fs.mkdtempSync(path.join(os.tmpdir(), "zora-r13-ws-"));
    const port = await getFreePort();
    proc = Bun.spawn(["bun", "run", "src/index.ts"], {
      cwd: path.resolve(import.meta.dir, ".."),
      env: {
        ...process.env,
        HOME: tmpHome,
        ZORA_USER: "default",
        ZORA_HOME: path.join(tmpHome, ".zora"),
        ZORA_WORKSPACE: tmpWs,
        ZORA_AGENT_PORT: String(port)
      },
      stdout: "pipe",
      stderr: "pipe"
    });

    const health = await waitForHealth(port);
    expect(RuntimeCapabilitiesSchema.parse(health["capabilities"])).toEqual({
      ...RUNTIME_CAPABILITIES,
      replay_versions: [...RUNTIME_CAPABILITIES.replay_versions]
    });

    const frames: ZoraEvent[] = [];
    const waiters: Array<() => void> = [];
    const ws = new WebSocket(`ws://127.0.0.1:${port}`);
    ws.addEventListener("message", (evt) => {
      const parsed = ZoraEventSchema.parse(JSON.parse(String(evt.data)));
      frames.push(parsed);
      for (const wake of waiters.splice(0)) wake();
    });
    const waitFor = async (predicate: (evt: ZoraEvent) => boolean, from = 0): Promise<ZoraEvent> => {
      const deadline = Date.now() + 8000;
      while (true) {
        for (let i = from; i < frames.length; i += 1) {
          if (predicate(frames[i]!)) return frames[i]!;
        }
        if (Date.now() > deadline) {
          throw new Error(`Timed out waiting for WS frame. Seen: ${frames.slice(from).map((f) => f.type).join(", ")}`);
        }
        await new Promise<void>((resolve) => {
          const timer = setTimeout(resolve, 100);
          waiters.push(() => {
            clearTimeout(timer);
            resolve();
          });
        });
      }
    };

    try {
      await new Promise<void>((resolve, reject) => {
        ws.addEventListener("open", () => resolve(), { once: true });
        ws.addEventListener("error", (err) => reject(err), { once: true });
      });

      const initialCaps = await waitFor((evt) => evt.type === "system.capabilities");
      expect(initialCaps.seq).toBe(0);
      expect(initialCaps.payload["capabilities"]).toEqual(RUNTIME_CAPABILITIES);

      const capStart = frames.length;
      ws.send(JSON.stringify({
        command_id: "cmd_caps",
        type: "system.capabilities",
        created_at: Date.now(),
        actor_id: "e2e_local_ui",
        target_device_id: "local",
        payload: {}
      }));
      const queriedCaps = await waitFor(
        (evt) => evt.type === "system.capabilities" && evt.payload?.["command_id"] === "cmd_caps",
        capStart
      );
      expect(queriedCaps.payload["capabilities"]).toEqual(RUNTIME_CAPABILITIES);

      const local = { created_at: Date.now(), actor_id: "e2e_local_ui", target_device_id: "local" };
      ws.send(JSON.stringify({
        ...local, command_id: "cmd_blank", type: "run.create", payload: { run_id: "   " }
      }));
      const rejection = await waitFor((evt) => evt.payload?.command_id === "cmd_blank");
      expect(rejection.type).toBe("error");
      expect(rejection.payload.code).toBe("INVALID_INPUT");
      ws.send(JSON.stringify({ ...local, command_id: "cmd_list", type: "run.list", payload: {} }));
      expect((await waitFor((evt) => evt.type === "run.list_response")).payload.runs).toEqual([]);

      const runId = `run_ws_v2_${Date.now()}`;
      const runStart = frames.length;
      ws.send(JSON.stringify({
        command_id: "cmd_run",
        type: "run.create",
        created_at: Date.now(),
        actor_id: "e2e_local_ui",
        target_device_id: "local",
        payload: {
          run_id: runId,
          model_id: "mock-backend",
          input: [{ type: "text", text: "你好" }],
          privacy_mode: "local_only"
        }
      }));
      await waitFor((evt) => evt.type === "run.completed" && evt.run_id === runId, runStart);

      const collected: number[] = [];
      let fromSeq = 1;
      let fixedThrough: number | null = null;
      for (let page = 1; page <= 20; page += 1) {
        const start = frames.length;
        const commandId = `cmd_replay_p${page}`;
        ws.send(JSON.stringify({
          command_id: commandId,
          type: "events.replay",
          created_at: Date.now(),
          actor_id: "e2e_local_ui",
          target_device_id: "local",
          payload: {
            run_id: runId,
            from_seq: fromSeq,
            limit: 2,
            through_seq: fixedThrough,
            replay_version: 2
          }
        }));
        const receipt = await waitFor(
          (evt) => evt.type === "events.replay_response" && evt.payload?.["command_id"] === commandId,
          start
        );
        expect(receipt.seq).toBe(0);
        const payload = EventsReplayResponsePayloadSchema.parse(receipt.payload);
        expect(payload.ok).toBe(true);
        const pageEvents = frames
          .slice(start)
          .filter((evt) => evt.is_replay === true && evt.command_id === commandId);
        expect(pageEvents).toHaveLength(payload.returned_count);
        for (const evt of pageEvents) collected.push(evt.seq);
        fixedThrough ??= payload.through_seq;
        expect(payload.through_seq).toBe(fixedThrough);
        if (!payload.has_more) break;
        fromSeq = payload.next_from_seq!;
      }

      expect(fixedThrough).not.toBeNull();
      expect(collected).toEqual(Array.from({ length: fixedThrough! }, (_, idx) => idx + 1));

      // Simulate a query failure in the isolated child process after normal replay.
      const childDb = new Database(path.join(tmpHome, ".zora/users/default/data/zora.db"), {
        readwrite: true, create: false
      });
      try {
        childDb.run("ALTER TABLE event_log RENAME TO unavailable_event_log");
      } finally {
        childDb.close();
      }
      ws.send(JSON.stringify({
        ...local, command_id: "cmd_storage", type: "events.replay",
        payload: { run_id: runId, replay_version: 2 }
      }));
      const failure = await waitFor((evt) => evt.payload?.command_id === "cmd_storage");
      expect(failure.type).toBe("events.replay_response");
      expect(EventsReplayResponsePayloadSchema.parse(failure.payload)).toMatchObject({
        ok: false, error: { code: "INTERNAL_ERROR" }, returned_count: 0, next_from_seq: null
      });
    } finally {
      ws.close();
    }
  }, 20000);
});
