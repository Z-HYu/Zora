import { observeFrame } from "./support/observeFrame";
import { afterEach, beforeEach, describe, expect, test } from "bun:test";
import { Database } from "bun:sqlite";
import fs from "fs";
import os from "os";
import path from "path";

interface WsEventFrame {
  type: string;
  run_id?: string;
  thread_id?: string;
  seq?: number;
  trace_id?: string;
  parent_event_id?: string;
  payload?: Record<string, unknown>;
}

function seedHistory(db: Database, when: number, status = "completed") {
  const threadId = crypto.randomUUID();
  const runId = crypto.randomUUID();
  const messageId = crypto.randomUUID();
  db.run("INSERT INTO threads(id,title,created_at,updated_at) VALUES (?,'History',?,?)", [threadId, when, when]);
  db.run(`INSERT INTO runs(id,thread_id,run_seq,device_id,status,input_json,started_at,updated_at)
          VALUES (?,?,1,'local',?,'[]',?,?)`, [runId, threadId, status, when, when]);
  db.run(`INSERT INTO messages(id,thread_id,run_id,role,content_json,created_at)
          VALUES (?,?,?,'user',?,?)`, [messageId, threadId, runId, JSON.stringify([{id: messageId, role:"user",content:"One"}]), when]);
  db.run(`INSERT INTO event_log(id,thread_id,run_id,seq,type,source,scope,payload_json,created_at)
          VALUES (?,?,?,1,'run.started','agent','local','{}',?)`, [crypto.randomUUID(), threadId, runId, when]);
  if (status === "waiting_for_approval") {
    const callId = crypto.randomUUID();
    db.run(`INSERT INTO tool_calls(id,run_id,message_id,tool_name,input_json,risk,status,created_at)
            VALUES (?,?,?,'file.read','{}','low','requested',?)`, [callId, runId, messageId, when]);
    db.run(`INSERT INTO approvals(id,run_id,tool_call_id,summary,details_json,status,created_at)
            VALUES (?,?,?,'review','{}','pending',?)`, [crypto.randomUUID(), runId, callId, when]);
  }
  return threadId;
}

async function getFreePort(): Promise<number> {
  const srv = Bun.serve({ port: 0, fetch: () => new Response("ok") });
  const port = srv.port!;
  srv.stop(true);
  return port;
}

async function waitForHealth(port: number, timeoutMs = 8000): Promise<void> {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    try {
      const res = await fetch(`http://127.0.0.1:${port}/health`);
      if (res.ok) return;
    } catch {
      // retry
    }
    await new Promise((r) => setTimeout(r, 80));
  }
  throw new Error(`Agent server on port ${port} did not become healthy in ${timeoutMs}ms`);
}

class TestWsClient {
  private ws: WebSocket;
  private frames: WsEventFrame[] = [];
  private waiters: Array<() => void> = [];

  private constructor(ws: WebSocket) {
    this.ws = ws;
    this.ws.addEventListener("message", (evt) => {
      try {
        const parsed = observeFrame(String(evt.data)) as WsEventFrame;
        this.frames.push(parsed);
        const pending = this.waiters.splice(0, this.waiters.length);
        for (const notify of pending) notify();
      } catch {
        // ignore non-json
      }
    });
  }

  static async connect(url: string, origin?: string): Promise<TestWsClient> {
    const ws = origin ? new WebSocket(url, { headers: { Origin: origin } }) : new WebSocket(url);
    await new Promise<void>((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error("WS connect timeout")), 5000);
      ws.addEventListener("open", () => {
        clearTimeout(timer);
        resolve();
      });
      ws.addEventListener("error", (err) => {
        clearTimeout(timer);
        reject(err);
      });
    });
    return new TestWsClient(ws);
  }

  sendCommand(type: string, payload: Record<string, unknown> = {}, locale?: string): void {
    this.ws.send(
      JSON.stringify({
        command_id: `cmd_${Math.random().toString(36).slice(2, 10)}`,
        type,
        locale,
        created_at: Date.now(),
        actor_id: "e2e_local_ui",
        target_device_id: "local",
        payload
      })
    );
  }

  async waitForFrame(
    predicate: (f: WsEventFrame) => boolean,
    fromIndex = 0,
    timeoutMs = 8000
  ): Promise<{ frame: WsEventFrame; index: number }> {
    const deadline = Date.now() + timeoutMs;
    while (true) {
      for (let i = fromIndex; i < this.frames.length; i++) {
        const f = this.frames[i]!;
        if (predicate(f)) return { frame: f, index: i };
      }
      const remaining = deadline - Date.now();
      if (remaining <= 0) {
        throw new Error(
          `Timeout waiting for WS frame. Seen types: ${this.frames
            .slice(fromIndex)
            .map((f) => f.type)
            .join(", ")}`
        );
      }
      await new Promise<void>((resolve) => {
        const timer = setTimeout(resolve, Math.min(remaining, 150));
        this.waiters.push(() => {
          clearTimeout(timer);
          resolve();
        });
      });
    }
  }

  getFrames(): WsEventFrame[] {
    return [...this.frames];
  }

  close(): void {
    this.ws.close();
  }
}

describe("Context & Memory real WebSocket E2E (with cold-restart hydration)", () => {
  let tmpHome: string;
  let tmpWs: string;
  let proc1: Bun.Subprocess | null = null;
  let proc2: Bun.Subprocess | null = null;

  beforeEach(() => {
    tmpHome = fs.mkdtempSync(path.join(os.tmpdir(), "zora-e2e-home-"));
    tmpWs = fs.mkdtempSync(path.join(os.tmpdir(), "zora-e2e-ws-"));
  });

  afterEach(async () => {
    for (const p of [proc1, proc2]) {
      if (p && p.exitCode === null) {
        p.kill();
        await p.exited;
      }
    }
    proc1 = null;
    proc2 = null;
    for (const dir of [tmpHome, tmpWs]) {
      if (fs.existsSync(dir)) {
        fs.rmSync(dir, { recursive: true, force: true });
      }
    }
  });

  function spawnAgent(port: number): Bun.Subprocess {
    return Bun.spawn(["bun", "run", "src/index.ts"], {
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
  }

  test("WebSocket commands on one connection preserve each run's language", async () => {
    const port = await getFreePort();
    proc1 = spawnAgent(port);
    await waitForHealth(port);
    const client = await TestWsClient.connect(`ws://127.0.0.1:${port}`);
    try {
      const turns = [
        { id: crypto.randomUUID(), locale: "en-US", expected: "Zora is running locally" },
        { id: crypto.randomUUID(), locale: "zh-CN", expected: "Zora 正在本机运行" }
      ];
      for (const { id, locale } of turns) {
        client.sendCommand("run.create", {
          run_id: id, thread_id: crypto.randomUUID(), model_id: "mock-backend",
          input: [{ type: "text", text: "/status" }]
        }, locale);
      }
      for (const { id, expected } of turns) {
        await client.waitForFrame(f => f.type === "run.completed" && f.run_id === id);
        const reply = client.getFrames().filter(f => f.type === "message.delta" && f.run_id === id)
          .map(f => f.payload?.["delta"]).join("");
        expect(reply).toContain(expected);
      }
      client.sendCommand("thread.delete", { thread_id: crypto.randomUUID() }, "en");
      const { frame } = await client.waitForFrame(f => f.type === "error" && f.payload?.["code"] === "THREAD_NOT_FOUND");
      expect(frame.payload?.["message"]).toBe("Thread not found");
    } finally {
      client.close();
    }
  });

  test("cold restart reports 41 interrupted conversations and protects 6 approvals", async () => {
    const port = await getFreePort();
    proc1 = spawnAgent(port);
    await waitForHealth(port);
    const db = new Database(path.join(tmpHome, ".zora", "users", "default", "data", "zora.db"), { readwrite: true });
    proc1.kill();
    await proc1.exited;
    const old = Date.now() - 100 * 86400000;
    const ids = Array.from({ length: 41 }, () => seedHistory(db, old, "running"));
    for (let i = 0; i < 6; i++) seedHistory(db, old, "waiting_for_approval");
    const next = await getFreePort();
    proc2 = spawnAgent(next);
    await waitForHealth(next);
    const desktop = await TestWsClient.connect(`ws://127.0.0.1:${next}`);
    const observer = await TestWsClient.connect(`ws://127.0.0.1:${next}`);
    try {
      const run_id = crypto.randomUUID();
      desktop.sendCommand("run.create", { thread_id: crypto.randomUUID(), run_id, model_id: "mock-backend", input: [{ type: "text", text: "/history delete 2 month" }]});
      const approval = await desktop.waitForFrame(f => f.type === "approval.requested" && f.run_id === run_id);
      expect(approval.frame.payload?.["summary"]).toContain("重启前中断 41 条");
      const count = db.query("SELECT COUNT(*) n FROM threads WHERE updated_at=?");
      expect(count.get(old)).toEqual({n:47});
      desktop.sendCommand("approval.resolve", {
        run_id, approval_id: approval.frame.payload?.["approval_id"],
        tool_call_id: approval.frame.payload?.["tool_call_id"], decision: "approved"
      });
      for (const client of [desktop, observer]) {
        const removed = await client.waitForFrame(f => f.type === "thread.history_removed");
        expect(removed.frame.payload?.["thread_ids"]).toEqual([...ids].sort());
      }
      await desktop.waitForFrame(f => f.type==="run.completed" && f.run_id===run_id);
      expect(count.get(old)).toEqual({n:6});
      expect(db.query("SELECT COUNT(*) n FROM approvals WHERE status='pending'").get()).toEqual({n:6});
      expect(desktop.getFrames().some(f => f.type==="message.delta" && String(f.payload?.["delta"]).includes("6 条待审批"))).toBe(true);
    } finally {
      desktop.close();
      observer.close();
      db.close();
    }
  }, 20000);

  test("a browser cannot start local management through a command or manual skill selection", async () => {
    const port = await getFreePort();
    proc1 = spawnAgent(port);
    await waitForHealth(port);
    const browser = await TestWsClient.connect(`ws://127.0.0.1:${port}`, "https://example.invalid");
    try {
      for (const request of [
        { input: [{ type: "text", text: "/history delete 1 month" }] },
        {
          input: [{ type: "text", text: "查看 Zora 状态" }],
          skill_selection: { mode: "explicit", id: "zora-self-management" }
        }
      ]) {
        const run_id = crypto.randomUUID();
        browser.sendCommand("run.create", {
          thread_id: crypto.randomUUID(), run_id, model_id: "mock-backend", ...request
        });
        const rejected = await browser.waitForFrame(f => f.type === "error" && f.run_id === run_id);
        expect(rejected.frame.payload?.["code"]).toBe("FORBIDDEN");
        expect(browser.getFrames().some(f => f.type === "run.started" && f.run_id === run_id)).toBe(false);
      }
    } finally {
      browser.close();
    }
  }, 20000);

  test("history cleanup waits for local approval and invalidates both clients after commit", async () => {
    const port = await getFreePort();
    proc1 = spawnAgent(port);
    await waitForHealth(port);
    const url = `ws://127.0.0.1:${port}`;
    const desktop = await TestWsClient.connect(url);
    const observer = await TestWsClient.connect(url);
    const db = new Database(path.join(tmpHome, ".zora", "users", "default", "data", "zora.db"), { readwrite: true });
    try {
      const old = Date.now() - 70 * 86400000;
      const oldThreadId = seedHistory(db, old);
      const run_id = crypto.randomUUID();
      desktop.sendCommand("run.create", { thread_id: crypto.randomUUID(), run_id, model_id: "mock-backend", input: [{ type: "text", text: "/history delete 1 month" }] });
      const approval = await desktop.waitForFrame(f => f.type === "approval.requested" && f.run_id === run_id);
      expect(approval.frame.payload?.["summary"]).toContain("永久删除 1 条");
      const find = db.query("SELECT id FROM threads WHERE id = ?");
      expect(find.get(oldThreadId)).not.toBeNull();
      const decision = {
        run_id, approval_id: approval.frame.payload?.["approval_id"],
        tool_call_id: approval.frame.payload?.["tool_call_id"], decision: "approved"
      };
      desktop.sendCommand("approval.list");
      const pending = await desktop.waitForFrame(f => f.type === "approval.list_response");
      expect(pending.frame.payload?.["approvals"]).toMatchObject([{
        id: decision.approval_id, run_id, thread_id: approval.frame.thread_id, tool_call_id: decision.tool_call_id
      }]);
      desktop.sendCommand("approval.resolve", { ...decision, tool_call_id: crypto.randomUUID() });
      const rejected = await desktop.waitForFrame(f => f.type === "error");
      expect(rejected.frame.payload?.["code"]).toBe("APPROVAL_NOT_FOUND");
      expect(find.get(oldThreadId)).not.toBeNull();
      desktop.sendCommand("approval.resolve", decision);
      for (const client of [desktop, observer]) {
        const removed = await client.waitForFrame(f => f.type === "thread.history_removed");
        expect(removed.frame.payload?.["thread_ids"]).toEqual([oldThreadId]);
      }
      await desktop.waitForFrame(f => f.type === "run.completed" && f.run_id === run_id);
      expect(find.get(oldThreadId)).toBeNull();
      expect(desktop.getFrames().some(f => f.type === "model.started" && f.run_id === run_id)).toBe(false);
      expect(desktop.getFrames().some(f => f.type === "message.delta" &&
        String(f.payload?.["delta"]).includes("已永久删除 1 条"))).toBe(true);
    } finally {
      db.close();
      desktop.close();
      observer.close();
    }
  }, 20000);

  test("restart expires an unconfirmed cleanup without touching history", async () => {
    const port = await getFreePort();
    proc1 = spawnAgent(port);
    await waitForHealth(port);
    const client = await TestWsClient.connect(`ws://127.0.0.1:${port}`);
    const db = new Database(path.join(tmpHome, ".zora", "users", "default", "data", "zora.db"), { readwrite: true });
    try {
      const run_id = crypto.randomUUID();
      const oldThreadId = seedHistory(db, 1);
      client.sendCommand("run.create", { thread_id: crypto.randomUUID(), run_id, model_id: "mock-backend", input: [{ type: "text", text: "/history delete 1 month" }] });
      await client.waitForFrame(f => f.type === "approval.requested");
      client.close();
      proc1.kill();
      await proc1.exited;
      const next = await getFreePort();
      proc2 = spawnAgent(next);
      await waitForHealth(next);
      expect(db.query("SELECT id FROM threads WHERE id=?").get(oldThreadId)).not.toBeNull();
      expect(db.query("SELECT status FROM runs WHERE id=?").get(run_id)).toEqual({status: "cancelled"});
      expect(db.query("SELECT status FROM approvals WHERE run_id=?").get(run_id)).toEqual({status: "cancelled"});
      expect(db.query("SELECT id FROM event_log WHERE run_id=? AND type='approval.expired'").get(run_id)).not.toBeNull();
    } finally {
      db.close();
      client.close();
    }
  }, 20000);

  test("local skill import, restart, explicit activation, replay and uninstall", async () => {
    const port = await getFreePort();
    proc1 = spawnAgent(port);
    await waitForHealth(port);
    const client = await TestWsClient.connect(`ws://127.0.0.1:${port}`);
    const dir = path.join(tmpWs, "meeting-notes");
    fs.mkdirSync(dir);
    fs.writeFileSync(path.join(dir, "SKILL.md"), "---\nname: meeting-notes\ndescription: Notes\n---\nSummarize the user's notes.");
    client.sendCommand("skill.import.preview", { path: dir });
    const preview = await client.waitForFrame(f => f.type === "skill.response");
    client.sendCommand("skill.import.commit", {token:preview.frame.payload?.["token"], enabled:true});
    await client.waitForFrame(f => f.type==="skill.response" && f.payload?.["id"]==="meeting-notes",preview.index+1);
    client.close();
    proc1.kill();
    await proc1.exited;
    const next = await getFreePort();
    proc2 = spawnAgent(next);
    await waitForHealth(next);
    const restarted = await TestWsClient.connect(`ws://127.0.0.1:${next}`);
    restarted.sendCommand("skill.list");
    const list = await restarted.waitForFrame(f => f.type==="skill.list_response");
    const row = (list.frame.payload?.["skills"] as Array<Record<string,unknown>>).find(s=>s["id"]==="meeting-notes")!;
    expect(row["enabled"]).toBe(true);
    expect(row).not.toHaveProperty("instructions");
    const run_id = crypto.randomUUID();
    restarted.sendCommand("run.create", { thread_id: crypto.randomUUID(), run_id, model_id: "mock-backend", input: [{ type: "text", text: "总结会议" }],skill_selection:{mode:"explicit",id:"meeting-notes"}});
    const done=await restarted.waitForFrame(f=>f.type==="run.completed"&&f.run_id===run_id);
    restarted.sendCommand("events.replay", { run_id, from_seq: 1, replay_version: 2 });
    const replay=await restarted.waitForFrame(f=>f.type==="skill.activated",done.index+1);
    expect(replay.frame.payload?.["digest"]).toEqual(row["digest"]);
    expect(replay.frame.payload?.["selection"]).toBe("explicit");
    restarted.sendCommand("skill.uninstall",{id:row["id"],revision:row["revision"]});
    await restarted.waitForFrame(f=>f.type==="skill.response" && f.payload?.["id"]==="meeting-notes");
    expect(fs.existsSync(path.join(dir,"SKILL.md"))).toBe(true);
    restarted.close();
  }, 20000);

  test("full lifecycle: memory WS commands -> run.create with recall + trace -> cold restart -> new run with thread history", async () => {
    const port1 = await getFreePort();
    proc1 = spawnAgent(port1);
    await waitForHealth(port1);

    const client1 = await TestWsClient.connect(`ws://127.0.0.1:${port1}`);

    // 1. Write preference memory via WS command
    client1.sendCommand("memory.write", {
      kind: "preference",
      content: "E2E 用户偏好使用 TypeScript 和中文注释",
      pinned: true,
      metadata: { tags: ["e2e"] }
    });
    const { frame: writeResp } = await client1.waitForFrame(
      (f) => f.type === "memory.write_response"
    );
    const writtenItem = writeResp.payload?.["item"] as Record<string, unknown>;
    const memId = String(writtenItem["id"]);
    expect(memId).toStartWith("mem_");

    // 2. Verify secret rejection over WS
    const errFromIdx = client1.getFrames().length;
    client1.sendCommand("memory.write", {
      kind: "note",
      content: "bad secret sk-TestSecret1234567890"
    });
    const { frame: errResp } = await client1.waitForFrame(
      (f) => f.type === "memory.error",
      errFromIdx
    );
    expect(errResp.payload?.["code"]).toBe("MEMORY_SECRET_REJECTED");

    // 3. Create first run turn and wait for run.completed
    const thread_id = crypto.randomUUID();
    const runId = crypto.randomUUID();
    const turn1FromIdx = client1.getFrames().length;
    client1.sendCommand("run.create", {
      thread_id,
      run_id: runId,
      input: [{ type: "text", text: "你好，请介绍一下我的开发偏好" }],
      privacy_mode: "local_only"
    });

    await client1.waitForFrame(
      (f) => f.type === "run.completed" && f.run_id === runId,
      turn1FromIdx
    );

    const turn1Frames = client1.getFrames().slice(turn1FromIdx).filter((f) => f.run_id === runId);
    const turn1Types = turn1Frames.map((f) => f.type);
    expect(turn1Types).toContain("run.started");
    expect(turn1Types).toContain("memory.injected");
    expect(turn1Types).toContain("context.assembled");
    expect(turn1Types).toContain("model.started");
    expect(turn1Types).toContain("model.completed");
    expect(turn1Types).toContain("run.completed");

    const memInjected = turn1Frames.find((f) => f.type === "memory.injected")!;
    expect(memInjected.payload?.["memory_ids"]).toContain(memId);
    const firstTraceId = turn1Frames.find((f) => f.type === "run.started")!.trace_id;
    expect(firstTraceId).toBeString();

    // 4. Cold restart: kill process #1, boot process #2 against same SQLite DB
    client1.close();
    proc1.kill();
    await proc1.exited;
    proc1 = null;

    const port2 = await getFreePort();
    proc2 = spawnAgent(port2);
    await waitForHealth(port2);

    const client2 = await TestWsClient.connect(`ws://127.0.0.1:${port2}`);

    // Verify memory persisted across restart
    client2.sendCommand("memory.list", {});
    const { frame: listResp } = await client2.waitForFrame(
      (f) => f.type === "memory.list_response"
    );
    const listedItems = (listResp.payload?.["items"] as Array<Record<string, unknown>>) ?? [];
    expect(listedItems.some((it) => it["id"] === memId)).toBe(true);

    // 5. A new run in the same thread includes the prior conversation after restart.
    const nextRunId = crypto.randomUUID();
    const turn2FromIdx = client2.getFrames().length;
    client2.sendCommand("run.create", {
      thread_id,
      run_id: nextRunId,
      input: [{ type: "text", text: "你好，基于刚才的对话继续回答" }],
      privacy_mode: "local_only"
    });
    await client2.waitForFrame(
      (f) => f.type === "run.completed" && f.run_id === nextRunId,
      turn2FromIdx
    );

    const turn2Frames = client2.getFrames().slice(turn2FromIdx).filter((f) => f.run_id === nextRunId);
    const secondTraceId = turn2Frames.find((f) => f.type === "run.started")?.trace_id;
    expect(secondTraceId).toBeString();
    expect(secondTraceId).not.toBe(firstTraceId);

    const ctx1 = turn1Frames.find((f) => f.type === "context.assembled")!.payload as Record<
      string,
      unknown
    >;
    const ctx2 = turn2Frames.find((f) => f.type === "context.assembled")!.payload as Record<
      string,
      unknown
    >;
    // Turn 2 includes hydrated Turn 1 user + assistant messages, so conversation tokens must grow
    const conv1 = (ctx1["breakdown"] as Record<string, number>)["conversation"]!;
    const conv2 = (ctx2["breakdown"] as Record<string, number>)["conversation"]!;
    expect(conv2).toBeGreaterThan(conv1);

    // 6. Each run has an independent replay stream and trace.
    for (const [id, trace] of [[runId, firstTraceId], [nextRunId, secondTraceId]]) {
      const replayFromIdx = client2.getFrames().length;
      client2.sendCommand("events.replay", { run_id: id, from_seq: 1, replay_version: 2 });
      const { frame } = await client2.waitForFrame(f => f.type === "events.replay_response", replayFromIdx);
      expect(frame.payload?.["ok"]).toBe(true);
      const replay = client2.getFrames().slice(replayFromIdx).filter(f => f.run_id);
      expect(replay[0]).toMatchObject({ type: "run.started", seq: 1, thread_id, run_id: id, trace_id: trace });
      expect(replay.at(-1)).toMatchObject({ type: "run.completed", thread_id, run_id: id, trace_id: trace });
      expect(replay.every(f => f.run_id === id)).toBe(true);
    }

    // 7. Delete memory via WS and verify forgotten
    client2.sendCommand("memory.delete", { id: memId });
    const { frame: delResp } = await client2.waitForFrame(
      (f) => f.type === "memory.delete_response"
    );
    expect(delResp.payload?.["ok"]).toBe(true);

    client2.close();
  }, 20000);
});
