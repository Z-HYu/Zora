import { expect, test } from "bun:test";
import { Database } from "bun:sqlite";
import { EventSchema, MessageSchema } from "@ag-ui/core/schemas";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";

test("real socket and SQLite agree before delivery, after stop and after a hard restart", async () => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), "zora-agui-"));
  const home = path.join(root, ".zora");
  const threadId = crypto.randomUUID();
  let agent: ReturnType<typeof Bun.spawn> | undefined;
  let socket: WebSocket | undefined;
  let db: Database | undefined;
  const frames: ReturnType<typeof EventSchema.parse>[] = [];
  const faults: unknown[] = [];
  async function waitFor<T>(read: () => T | undefined): Promise<T> {
    for (let i = 0; i < 800; i++) {
      if (faults.length) throw faults[0];
      const value = read();
      if (value !== undefined) return value;
      await Bun.sleep(10);
    }
    throw new Error("Timed out: " + frames.slice(-20).map(e => e.type === "CUSTOM" ? e.name : e.type));
  }
  async function start() {
    const probe = Bun.serve({ hostname: "127.0.0.1", port: 0, fetch: () => new Response() });
    const port = probe.port!;
    probe.stop(true);
    agent = Bun.spawn(["bun", "run", "src/index.ts"], {
      cwd: path.resolve(import.meta.dir, ".."),
      env: { ...process.env, HOME: root, ZORA_HOME: home, ZORA_USER: "default",
        ZORA_AGENT_PORT: String(port), ZORA_WORKSPACE: root },
      stdout: "ignore", stderr: "pipe"
    });
    for (let i = 0; i < 120; i++) {
      if (agent.exitCode !== null) throw new Error(await new Response(agent.stderr as ReadableStream<Uint8Array>).text());
      if (await fetch("http://127.0.0.1:" + port + "/health").then(r => r.ok).catch(() => false)) break;
      await Bun.sleep(50);
    }
    frames.length = 0;
    socket = new WebSocket("ws://127.0.0.1:" + port);
    socket.onmessage = event => {
      try {
        const raw = JSON.parse(String(event.data));
        expect(raw).not.toHaveProperty("payload");
        expect(raw).not.toHaveProperty("schema_version");
        expect(raw.metadata).not.toHaveProperty("zora");
        const frame = EventSchema.parse(raw);
        expect(frame).toEqual(raw);
        if (frame.type === "RUN_STARTED" || frame.type === "RUN_FINISHED") {
          expect(frame.threadId).toBe(threadId);
          expect(frame.metadata).not.toHaveProperty("threadId");
          expect(frame.metadata).not.toHaveProperty("runId");
        }
        frames.push(frame);
      } catch (error) { faults.push(error); }
    };
    await waitFor(() => frames.find(e => e.type === "CUSTOM" && e.name === "system.capabilities"));
  }
  function send(type: string, payload: object) {
    socket!.send(JSON.stringify({ command_id: crypto.randomUUID(), type, payload,
      actor_id: "e2e_local_ui", target_device_id: "local", created_at: Date.now() }));
  }
  try {
    await start();
    db = new Database(path.join(home, "users/default/data/zora.db"), { readonly: true });
    const columns = (table: string) => db!.query<{ name: string; type: string; pk: number }, []>(
      "PRAGMA table_info(" + table + ")").all();
    expect(columns("messages").map(c => c.name)).toEqual([
      "id","thread_id","run_id","role","content_json","created_at","last_seq","frame_count","updated_at"
    ]);
    expect(columns("messages").find(c => c.name === "content_json")?.type).toBe("TEXT");
    expect(columns("message_frames").filter(c => c.pk).map(c => c.name)).toEqual(["run_id","seq"]);
    expect(columns("event_log").map(c => c.name)).toEqual([
      "id","thread_id","run_id","seq","type","source","scope","trace_id","parent_event_id","payload_json","created_at"
    ]);
    const assistant = db.query<{ id: string; content_json: string; last_seq: number; frame_count: number }, [string]>(
      "SELECT * FROM messages WHERE run_id=? AND role='assistant'");
    for (const stop of ["cancel", "restart"]) {
      const runId = crypto.randomUUID();
      send("run.create", { thread_id: threadId, run_id: runId, model_id: "mock-backend", privacy_mode: "local_only",
        input: [{ type: "text", text: "generate " + "a long example ".repeat(30) }] });
      const first = await waitFor(() => frames.find(e => e.type === "TEXT_MESSAGE_CONTENT" &&
        e.metadata?.["role"] === "assistant" && e.metadata["runId"] === runId));
      const seq = first.metadata!["seq"] as number;
      const open = assistant.get(runId)!;
      expect(open.content_json).toBe("[]");
      expect(open.last_seq).toBeGreaterThanOrEqual(seq);
      const staged = db.query<{ frame_json: string }, [string, number]>(
        "SELECT frame_json FROM message_frames WHERE run_id = ? AND seq = ?").get(runId, seq)!;
      expect(JSON.parse(staged.frame_json)).toEqual(first);
      if (stop === "cancel") {
        send("run.cancel", { run_id: runId });
        const done = await waitFor(() => frames.find(e => e.type === "RUN_FINISHED" && e.runId === runId));
        expect(done).toMatchObject({ outcome: { type: "cancelled" }, metadata: { interruptedMessageId: open.id } });
      } else {
        agent!.kill("SIGKILL");
        await agent!.exited;
        socket!.close();
        // Simulate an incomplete stage at startup, keeping the journal authoritative.
        const repairFixture = new Database(path.join(home, "users/default/data/zora.db"));
        repairFixture.run("DELETE FROM message_frames WHERE run_id = ? AND seq = ?", [runId, seq]);
        repairFixture.close();
        await start();
      }
      const saved = assistant.get(runId)!;
      const parts = db.query<{ delta: string }, [string, string]>(
        "SELECT json_extract(payload_json, '$.delta') AS delta FROM event_log WHERE run_id=? AND type='message.delta' " +
        "AND json_extract(payload_json,'$.message_id')=? ORDER BY seq").all(runId, saved.id);
      const snapshot = JSON.parse(saved.content_json).map((message: unknown) => MessageSchema.parse(message));
      expect(snapshot[0]).toMatchObject({ role: "assistant", id: open.id, content: parts.map(p => p.delta).join("") });
      expect(snapshot[0]).not.toHaveProperty("status");
      expect(saved.frame_count).toBeGreaterThanOrEqual(parts.length + 1);
      expect(db.query("SELECT status FROM runs WHERE id=?").get(runId)).toEqual({ status: "cancelled" });
      expect(db.query("SELECT COUNT(*) AS n FROM message_frames WHERE run_id=?").get(runId)).toEqual({ n: 0 });
      expect(db.query("PRAGMA foreign_key_check").all()).toEqual([]);
      expect(db.query("PRAGMA integrity_check").get()).toEqual({ integrity_check: "ok" });
    }
    expect(faults).toEqual([]);
  } finally {
    db?.close();
    socket?.close();
    agent?.kill();
    await agent?.exited;
    fs.rmSync(root, { recursive: true, force: true });
  }
}, 30000);
