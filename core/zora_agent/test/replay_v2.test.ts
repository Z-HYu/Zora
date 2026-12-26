import { observeFrame } from "./support/observeFrame";
import { Database } from "bun:sqlite";
import { afterEach, describe, expect, test } from "bun:test";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { EventBus } from "../src/agent/events";
import { sqlite } from "../src/database/db";
import { eventRepository, runRepository, threadRepository } from "../src/database/repository";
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
  CommandAckPayloadSchema,
  EventsReplayResponsePayloadSchema,
  DomainIdSchema,
  MAX_REPLAY_LIMIT,
  RUNTIME_CAPABILITIES,
  RuntimeCapabilitiesSchema,
  ZoraEventSchema,
  createZoraEvent,
  type ZoraEvent
} from "../src/events/protocol";
import {
  createReplayErrorEvent,
  handleEventsReplay
} from "../src/events/replay";

const replayThreads = new Set<string>();

// Gap and corruption fixtures must never be recovered as live work by another suite.
afterEach(() => {
  for (const id of replayThreads) threadRepository.deleteThread(id);
  replayThreads.clear();
});

function createRunWithEvents(count: number) {
  const threadId = crypto.randomUUID();
  const runId = crypto.randomUUID();
  const messageId = crypto.randomUUID();
  threadRepository.createThread(threadId, "Replay V2 test");
  replayThreads.add(threadId);
  const runSeq = runRepository.createRun(runId, threadId, "device_local", []);
  const events: ZoraEvent[] = [];
  for (let seq = 1; seq <= count; seq += 1) {
    const evt = createZoraEvent(
      "message.delta",
      seq,
      { message_id: messageId, delta: `chunk-${seq}` },
      { runId, threadId, runSeq, source: "agent", scope: "local" }
    );
    eventRepository.addEvent(evt);
    events.push(evt);
  }
  return { runId, threadId, events };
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

describe("EventBus atomic sequence guarantees", () => {
  afterEach(() => {
    sqlite.run("DROP TRIGGER IF EXISTS reject_r13_event");
    sqlite.run("DROP TRIGGER IF EXISTS reject_r13_audit");
  });

  test("event_log and audit_events failures roll back atomically without advancing seq", async () => {
    const { runId, threadId } = createRunWithEvents(0);
    const bus = new EventBus();
    const delivered: ZoraEvent[] = [];
    bus.subscribe((evt) => {
      delivered.push(evt);
    });

    const first = await bus.publish("run.started", { status: "running" }, { runId, threadId });
    expect(first.seq).toBe(1);
    expect(delivered).toHaveLength(1);

    sqlite.run(`CREATE TEMP TRIGGER reject_r13_event BEFORE INSERT ON event_log
      WHEN NEW.run_id = '${runId}' AND NEW.type = 'message.started'
      BEGIN SELECT RAISE(ABORT, 'simulated event failure'); END`);
    await expect(
      bus.publish("message.started", { message_id: crypto.randomUUID(), role: "assistant" }, { runId, threadId })
    ).rejects.toThrow("simulated event failure");
    sqlite.run("DROP TRIGGER reject_r13_event");

    expect(delivered).toHaveLength(1);
    expect(eventRepository.getNextPosition(runId).seq).toBe(2);

    sqlite.run(`CREATE TEMP TRIGGER reject_r13_audit BEFORE INSERT ON audit_events
      WHEN NEW.run_id = '${runId}' AND NEW.event_type = 'tool.progress'
      BEGIN SELECT RAISE(ABORT, 'simulated audit failure'); END`);
    await expect(
      bus.publish("tool.progress", { ok: true }, { runId, threadId })
    ).rejects.toThrow("simulated audit failure");
    sqlite.run("DROP TRIGGER reject_r13_audit");

    expect(delivered).toHaveLength(1);
    const committed = await bus.publish("run.completed", { status: "completed" }, { runId, threadId });
    expect(committed.seq).toBe(2);
    expect(eventRepository.getEventsForRun(runId).map((e) => e.seq)).toEqual([1, 2]);
    expect(eventRepository.getEventsForRun(runId)[0]?.thread_id).toBe(threadId);
  });

  test("persist: false emits seq 0 without touching event_log or advancing persisted seq", async () => {
    const { runId } = createRunWithEvents(0);
    const bus = new EventBus();

    const first = await bus.publish("run.started", { status: "running" }, { runId });
    expect(first.seq).toBe(1);

    const ephemeral = await bus.publish(
      "step.started",
      { step_name: "transient" },
      { runId, persist: false }
    );
    expect(ephemeral).toMatchObject({ run_seq: 1, seq: 0 });

    const second = await bus.publish("run.completed", { status: "completed" }, { runId });
    expect(second.seq).toBe(2);
    expect(eventRepository.getEventsForRun(runId).map((e) => e.seq)).toEqual([1, 2]);
  });

  test("sequence follows committed history across restart and resets on a new turn", async () => {
    const { runId } = createRunWithEvents(0);
    const bus1 = new EventBus();
    const first = await bus1.publish("run.started", {}, { runId });
    expect(first).toMatchObject({ run_seq: 1, seq: 1 });
    for (const run_seq of [undefined, 0, -1, 1.5]) {
      expect(ZoraEventSchema.safeParse({ ...first, run_seq }).success).toBe(false);
    }
    expect((await bus1.publish("message.started", { message_id: crypto.randomUUID(), role: "assistant" }, { runId })).seq).toBe(2);

    const bus2 = new EventBus();
    expect(await bus2.publish("run.completed", {}, { runId })).toMatchObject({ run_seq: 1, seq: 3 });

    runRepository.updateRunStatus(runId, "completed");
    const secondRunId = crypto.randomUUID();
    runRepository.createRun(secondRunId, runRepository.getRun(runId)!.threadId, "device_local", []);
    expect(await bus2.publish("run.started", {}, { runId: secondRunId })).toMatchObject({ run_seq: 2, seq: 1 });
    expect(eventRepository.getNextPosition(runId).seq).toBe(4);
  });

  test("unique index rejects duplicate (run_id, seq) inserts and addEvent rejects seq <= 0", () => {
    const { runId } = createRunWithEvents(0);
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

  test("rejects version 1 and unversioned requests without streaming any events", () => {
    const { runId } = createRunWithEvents(3);
    for (const payload of [{ run_id: runId, from_seq: 2 }, { run_id: runId, from_seq: 2, replay_version: 1 }]) {
      const frames = captureReplay({ command_id: "cmd_v1", payload });
      expect(frames).toHaveLength(1);
      expect(frames[0]).toMatchObject({
        type: "events.replay_response", seq: 0,
        payload: { ok: false, error: { code: "UNSUPPORTED_REPLAY_VERSION" } }
      });
    }
  });

  test("handles empty history, caught-up cursor, and unknown or deleted runs", () => {
    const { runId: emptyRun } = createRunWithEvents(0);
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

    const { runId: doneRun } = createRunWithEvents(3);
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
      payload: { run_id: crypto.randomUUID(), from_seq: 1, replay_version: 2 }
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
    const { runId } = createRunWithEvents(5);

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
    eventRepository.addEvent(createZoraEvent("message.delta", 6, { message_id: runId, delta: "live-6" }, { runId }));
    eventRepository.addEvent(createZoraEvent("message.delta", 7, { message_id: runId, delta: "live-7" }, { runId }));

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

  test("reports HISTORY_GAP in a page or before the requested cursor", () => {
    const { runId: gapRun } = createRunWithEvents(0);
    for (const seq of [1, 2, 4, 5]) {
      eventRepository.addEvent(createZoraEvent("message.delta", seq, { message_id: gapRun, delta: String(seq) }, { runId: gapRun }));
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

    const boundary = captureReplay({
      command_id: "cmd_gap_boundary",
      payload: { run_id: gapRun, from_seq: 1, limit: 2, replay_version: 2 }
    });
    expect(boundary).toHaveLength(3);
    expect(boundary[2]!["payload"]).toMatchObject({
      ok: false, next_from_seq: 3, error: { code: "HISTORY_GAP", expected_seq: 3, actual_seq: 4 }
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

    const tail = captureReplay({
      command_id: "cmd_gap_tail",
      payload: { run_id: gapRun, from_seq: 6, replay_version: 2 }
    });
    expect(tail).toHaveLength(1);
    expect(tail[0]!["payload"]).toMatchObject({
      ok: false, error: { code: "HISTORY_GAP", expected_seq: 3, actual_seq: 4 }
    });
  });

  test("returns one failure receipt and only the decodable prefix for corrupt history", () => {
    for (const [column, invalid] of [["payload_json", "invalid"], ["payload_json", "{}"], ["type", "invalid"]] as const) {
      const { runId } = createRunWithEvents(3);
      sqlite.run(`UPDATE event_log SET ${column} = ? WHERE run_id = ? AND seq = 2`, [invalid, runId]);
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
    const { runId } = createRunWithEvents(3);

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
    checkCode({ run_id: runId, limit: Number.MAX_SAFE_INTEGER + 1, replay_version: 2 }, "INVALID_INPUT");
    checkCode({ run_id: runId, from_seq: 1.5, replay_version: 2 }, "INVALID_INPUT");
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
      const parsed = observeFrame(String(evt.data));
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
      const request = async (type: string, payload: Record<string, unknown> = {}) => {
        const command_id = crypto.randomUUID();
        ws.send(JSON.stringify({ ...local, command_id, type, payload }));
        return waitFor(evt => evt.payload?.command_id === command_id);
      };
      const expectAck = async (commandId: string, type: string, ids: Record<string, string>) => {
        const ack = await waitFor(evt => evt.type === "command.ack" && evt.payload.command_id === commandId);
        expect(ack).toMatchObject({
          seq: 0, scope: "local", source: "system",
          payload: { command_id: commandId, command_type: type, ...ids }
        });
        expect(ack.command_id).toBe(commandId);
        expect(CommandAckPayloadSchema.parse(ack.payload)).toEqual(ack.payload);
      };
      expect((await request("thread.list")).payload.threads).toEqual([]);
      expect(initialCaps.payload.capabilities.replay_versions).toEqual([2]);
      const thread_id = crypto.randomUUID();
      const created = await request("thread.create", { thread_id, title: "First" });
      expect(created).toMatchObject({
        type: "thread.created", payload: { thread: { latest_run_seq: null, latest_event_seq: 0 } }
      });
      await expectAck(created.payload.command_id, "thread.create", { thread_id });
      const renamed = await request("thread.rename", { thread_id, title: "Renamed" });
      expect(renamed.payload.title).toBe("Renamed");
      await expectAck(renamed.payload.command_id, "thread.rename", { thread_id });
      expect((await request("run.list", { thread_id })).payload.runs).toEqual([]);
      const runId = crypto.randomUUID();
      const runStart = frames.length;
      ws.send(JSON.stringify({
        command_id: "cmd_run",
        type: "run.create",
        created_at: Date.now(),
        actor_id: "e2e_local_ui",
        target_device_id: "local",
        payload: {
          thread_id,
          run_id: runId,
          model_id: "mock-backend",
          input: [{ type: "text", text: "你好" }],
          privacy_mode: "local_only"
        }
      }));
      const input = [{ type: "text", text: "第二轮" }];
      await expectAck("cmd_run", "run.create", { thread_id, run_id: runId });
      const busy = await request("run.create", { thread_id, run_id: crypto.randomUUID(), input });
      expect(busy.payload.code).toBe("THREAD_BUSY");
      await waitFor((evt) => evt.type === "run.completed" && evt.run_id === runId, runStart);
      const duplicate = await request("run.create", { thread_id, run_id: runId, input });
      expect(duplicate.payload.code).toBe("RUN_ALREADY_EXISTS");

      const second = crypto.randomUUID();
      ws.send(JSON.stringify({
        ...local, command_id: "cmd_run_2", type: "run.create",
        payload: { thread_id, run_id: second, model_id: "mock-backend", input }
      }));
      await waitFor(evt => evt.type === "run.completed" && evt.run_id === second);
      const threads = (await request("thread.list")).payload.threads;
      expect(threads).toMatchObject([{
        id: thread_id, title: "Renamed", active_run_id: null, latest_run_id: second, latest_run_seq: 2
      }]);
      const runs = (await request("run.list", { thread_id })).payload.runs;
      expect(runs).toMatchObject([{ id: second, run_seq: 2 }, { id: runId, run_seq: 1 }]);
      const messageIds = new Set<string>();
      for (const [index, id] of [runId, second].entries()) {
        const events = frames.filter(evt => evt.run_id === id && evt.seq > 0);
        expect(events[0]).toMatchObject({ type: "run.started", seq: 1 });
        expect(events.map(evt => evt.seq)).toEqual(events.map((_, index) => index + 1));
        expect(events.every(evt => evt.thread_id === thread_id && evt.run_seq === index + 1)).toBe(true);
        expect(new Set(events.map(evt => evt.event_id)).size).toBe(events.length);
        const starts = events.filter(evt => evt.type === "message.started");
        expect(starts).toHaveLength(2);
        for (const start of starts) {
          const messageId = DomainIdSchema.parse(start.payload.message_id);
          messageIds.add(messageId);
          const parts = events.filter(evt => evt.payload.message_id === messageId);
          expect(parts.some(evt => evt.type === "message.delta")).toBe(true);
          expect(parts.at(-1)?.type).toBe("message.completed");
        }
      }
      expect(messageIds.size).toBe(4);
      const newest = (await request("thread.messages", { thread_id, limit: 2 })).payload;
      expect(newest.has_more).toBe(true);
      expect(newest.messages).toMatchObject([{ run_id: second, run_seq: 2 }, { run_id: second, run_seq: 2 }]);
      expect(newest.messages[0].content_json[0].content).toBe("第二轮");
      const assistant = newest.messages[1];
      const visible = frames.filter(e => e.run_id === second && e.type === "message.delta" &&
        e.payload.message_id === assistant.id);
      expect(assistant.content_json[0]).toMatchObject({
        id: assistant.id, role: "assistant", content: visible.map(e => e.payload.delta).join("")
      });
      const older = (await request("thread.messages", { thread_id, limit: 2, before_id: newest.next_before_id })).payload;
      expect(older.has_more).toBe(false);
      expect(older.messages).toMatchObject([{ run_id: runId, run_seq: 1 }, { run_id: runId, run_seq: 1 }]);
      expect(new Set([...older.messages, ...newest.messages].map(row => row.id))).toEqual(messageIds);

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
        expect(pageEvents.every(evt => evt.run_seq === 1)).toBe(true);
        for (const evt of pageEvents) collected.push(evt.seq);
        fixedThrough ??= payload.through_seq;
        expect(payload.through_seq).toBe(fixedThrough);
        if (!payload.has_more) break;
        fromSeq = payload.next_from_seq!;
      }

      expect(fixedThrough).not.toBeNull();
      expect(collected).toEqual(Array.from({ length: fixedThrough! }, (_, idx) => idx + 1));

      // A paused execution owns the thread until it resumes or is cancelled.
      const third = crypto.randomUUID();
      const control = async (type: string, model_id?: string) => {
        const commandId = crypto.randomUUID();
        ws.send(JSON.stringify({
          ...local, command_id: commandId, type, payload: { run_id: third, model_id }
        }));
        await expectAck(commandId, type, { thread_id, run_id: third });
      };
      ws.send(JSON.stringify({
        ...local, command_id: "cmd_run_3", type: "run.create",
        payload: { thread_id, run_id: third, input, model_id: "mock-backend" }
      }));
      await waitFor(evt => evt.run_id === third && evt.type === "message.completed");
      await control("run.pause");
      const pauseEvent = await waitFor(evt => evt.run_id === third && evt.type === "run.paused");
      const paused = (await request("thread.list")).payload.threads[0];
      expect(paused).toMatchObject({
        active_run_id: third, latest_run_seq: 3, latest_event_seq: pauseEvent.seq, status: "paused"
      });
      expect(await request("run.pause", { run_id: third })).toMatchObject({
        type: "error", seq: 0,
        payload: { command_type: "run.pause", code: "INVALID_RUN_STATE", run_id: third, thread_id }
      });
      const dbPath = path.join(tmpHome, ".zora/users/default/data/zora.db");
      const fault = new Database(dbPath, { readwrite: true, create: false });
      try {
        fault.run(`CREATE TRIGGER reject_change BEFORE INSERT ON event_log
          WHEN NEW.type = 'run.model_changed'
          BEGIN SELECT RAISE(ABORT, 'simulated publication failure'); END`);
        const uncertain = await request("run.model.set", { run_id: third, model_id: "mock-backend" });
        expect(uncertain).toMatchObject({
          type: "error", seq: 0,
          payload: {
            command_type: "run.model.set", run_id: third, thread_id, code: "COMMAND_OUTCOME_UNKNOWN"
          }
        });
        expect(frames.filter(evt => evt.payload?.command_id === uncertain.payload.command_id)).toHaveLength(1);
      } finally {
        fault.run("DROP TRIGGER IF EXISTS reject_change");
        fault.close();
      }
      await control("run.model.set", "mock-backend");
      expect((await request("run.create", { thread_id, input })).payload.code).toBe("THREAD_BUSY");
      await control("run.resume");
      await waitFor(evt => evt.run_id === third && evt.type === "run.status_changed" && evt.payload.status === "running");
      await control("run.cancel");
      await waitFor(evt => evt.run_id === third && evt.type === "run.cancelled");
      const stopped = (await request("run.list", { thread_id })).payload.runs[0];
      expect(stopped).toMatchObject({ id: third, run_seq: 3, status: "cancelled" });
      expect(stopped.completed_at).toBeNumber();
      const replay = await request("events.replay", { run_id: third, replay_version: 2 });
      const thirdEvents = frames.filter(evt => evt.is_replay && evt.run_id === third);
      expect(thirdEvents).toHaveLength(replay.payload.returned_count);
      expect(thirdEvents.every(evt => evt.run_seq === 3)).toBe(true);
      expect(thirdEvents.filter(evt => evt.type === "run.started")).toHaveLength(1);
      expect(thirdEvents.filter(evt => evt.type === "run.paused")).toHaveLength(1);
      expect(thirdEvents.at(-1)?.type).toBe("run.cancelled");

      const pending = await request("run.create", {
        thread_id, model_id: "mock-backend", input: [{ type: "text", text: "run echo approval-recovery" }]
      });
      const run_id = DomainIdSchema.parse(pending.payload.run_id);
      await waitFor(evt => evt.run_id === run_id && evt.type === "approval.requested");
      const approval = (await request("approval.list")).payload.approvals[0];
      const approval_id = approval.id;
      const tool_call_id = approval.tool_call_id;
      const resolution = { run_id, tool_call_id, approval_id, decision: "denied" };
      const decision = await request("approval.resolve", resolution);
      await expectAck(decision.payload.command_id, "approval.resolve", {
        thread_id, run_id, tool_call_id, approval_id
      });
      expect(frames.some(evt => evt.run_id === run_id && evt.type === "run.completed")).toBe(false);
      expect(await request("approval.resolve", resolution)).toMatchObject({
        type: "error", seq: 0,
        payload: { command_type: "approval.resolve", code: "APPROVAL_NOT_FOUND", run_id, tool_call_id, approval_id }
      });
      await waitFor(evt => evt.run_id === run_id && evt.type === "run.completed");
      const deleted = await request("thread.delete", { thread_id });
      expect(deleted.type).toBe("thread.deleted");
      await expectAck(deleted.payload.command_id, "thread.delete", { thread_id });
      const lateId = crypto.randomUUID();
      const late = await request("run.create", { thread_id, run_id: lateId, input });
      expect(late).toMatchObject({
        type: "error", seq: 0,
        payload: { command_type: "run.create", thread_id, run_id: lateId, code: "THREAD_DELETED" }
      });
      expect(await request("thread.create", { thread_id })).toMatchObject({
        type: "error", seq: 0, payload: { command_type: "thread.create", thread_id, code: "THREAD_DELETED" }
      });
      expect((await request("thread.list")).payload.threads).toEqual([]);
      expect(frames.some(evt => evt.run_id === lateId && evt.seq > 0)).toBe(false);
      const missing = await request("events.replay", { run_id: second, replay_version: 2 });
      expect(missing.payload.error.code).toBe("RUN_NOT_FOUND");

      // Simulate a query failure in the isolated child process after normal replay.
      const childDb = new Database(dbPath, {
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
