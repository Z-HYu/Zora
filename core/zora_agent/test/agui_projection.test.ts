import { expect, test } from "bun:test";
import { EventType } from "@ag-ui/core";
import { EventSchema, MessageSchema } from "@ag-ui/core/schemas";
import { Database } from "bun:sqlite";
import fs from "node:fs";
import path from "node:path";
import { EventBus } from "../src/agent/events";
import { AgentRunner } from "../src/agent/runner";
import { sqlite } from "../src/database/db";
import { eventRepository, messageRepository, runRepository, threadRepository, toolCallRepository } from "../src/database/repository";
import { toolSurface, toolUpdate } from "../src/events/surfaces";

function turn() {
  const threadId = crypto.randomUUID();
  const runId = crypto.randomUUID();
  threadRepository.createThread(threadId, "Test projection");
  runRepository.createRun(runId, threadId, "local", []);
  return { runId, threadId };
}

test("bad owners, duplicate ends, invalid patches and wrong content types cannot advance the journal", async () => {
  const bus = new EventBus();
  const ids = turn();
  const message = { message_id: crypto.randomUUID(), role: "assistant" };
  const callId = crypto.randomUUID();
  await bus.publish("run.started", {}, ids);
  await bus.publish("message.started", message, ids);
  await expect(bus.publish("message.delta", { ...message, delta: 5 }, ids)).rejects.toThrow();
  await expect(bus.publish("message.delta", { ...message, delta: "x" }, turn())).rejects.toThrow();
  await bus.publish("message.delta", { ...message, delta: "keep " }, ids);
  await bus.publish("message.completed", message, ids);
  await expect(bus.publish("message.completed", message, ids)).rejects.toThrow();
  await expect(bus.publish("tool.completed", {
    message_id: message.message_id, tool_call_id: callId, result: "unrelated"
  }, ids)).rejects.toThrow("Invalid tool result owner");
  expect(eventRepository.getNextPosition(ids.runId).seq).toBe(5);
  expect(() => sqlite.run("UPDATE messages SET content_json='{}' WHERE id=?", [message.message_id]))
    .toThrow("INVALID_MESSAGE_ARRAY");
  toolCallRepository.addToolCall(callId, ids.runId, message.message_id, "file.read", {}, "low");
  const delta = toolUpdate(callId, "completed");
  await expect(bus.publish("activity.delta", delta, ids)).rejects.toThrow("Missing activity");
  await bus.publish("activity.snapshot", toolSurface(callId, "file.read"), ids);
  await expect(bus.publish("activity.delta", { ...delta, patch: [
    ...delta.patch, { op: "replace", path: "/a2ui_operations/0/createSurface/catalogId", value: "remote" }
  ] }, ids)).rejects.toThrow("Invalid surface update");
  expect(eventRepository.getNextPosition(ids.runId).seq).toBe(6);
  const page = () => JSON.parse(messageRepository.pageForThread(ids.threadId, 10).messages[0]!.contentJson);
  expect(page()[1].content.a2ui_operations[0].createSurface.dataModel.tool.status).toBe("正在执行");
  await bus.publish("activity.delta", delta, ids);
  const active = page();
  expect(active[1].content.a2ui_operations[0].createSurface.dataModel.tool).toEqual({ name: "file.read", status: "已完成" });
  expect(JSON.stringify(active)).not.toContain('"patch"');
  sqlite.run("DELETE FROM message_frames WHERE run_id=? AND seq=3", [ids.runId]);
  await bus.publish("run.completed", { status: "completed" }, {
    ...ids, transition: { persist: () => runRepository.updateRunStatus(ids.runId, "completed") }
  });
  expect(page()).toEqual(active);
  expect(page()[0].content).toBe("keep ");
  threadRepository.deleteThread(ids.threadId);
});

test("AG-UI tool lifecycle and final activity are ordered, validated and replayable", async () => {
  const events = new EventBus();
  const frames: ReturnType<typeof EventSchema.parse>[] = [];
  events.subscribe((_, encoded) => { frames.push(EventSchema.parse(JSON.parse(encoded))); });
  const runner = new AgentRunner({ events });
  const state = runner.createRun({ input: [{ type: "text", text: "read package.json" }] });
  await runner.startRun(state.id);
  const tools = frames.filter(e => e.type.startsWith("TOOL_CALL") || e.type.startsWith("ACTIVITY"));
  expect(tools.map(e => e.type)).toEqual([EventType.TOOL_CALL_START,EventType.TOOL_CALL_ARGS,EventType.TOOL_CALL_END,
    EventType.ACTIVITY_SNAPSHOT,EventType.ACTIVITY_DELTA,EventType.TOOL_CALL_RESULT]);
  expect(tools[1]).toMatchObject({ delta: JSON.stringify({ path: "package.json" }) });
  const rows = messageRepository.pageForThread(state.threadId, 50).messages;
  const parts = rows.flatMap(row => JSON.parse(row.contentJson).map((part: unknown) => MessageSchema.parse(part)));
  expect(parts.filter(item => item.role === "activity")).toHaveLength(1);
  expect(parts.find(item => item.role === "assistant")?.toolCalls[0].function.arguments).toBe('{"path":"package.json"}');
  expect(frames.at(-1)?.type).toBe(EventType.RUN_FINISHED);
  threadRepository.deleteThread(state.threadId);
});

test("run errors retain the visible prefix and release staged frames atomically", async () => {
  const bus = new EventBus();
  const ids = turn();
  const message = { message_id: crypto.randomUUID(), role: "assistant" };
  await bus.publish("run.started", {}, ids);
  await bus.publish("message.started", message, ids);
  await bus.publish("message.delta", { ...message, delta: "partial" }, ids);
  await bus.publish("message.completed", message, ids);
  await bus.publish("run.failed", { status: "failed", error: "upstream error" }, {
    ...ids, transition: { persist: () => runRepository.updateRunStatus(ids.runId, "failed") }
  });
  const [row] = messageRepository.pageForThread(ids.threadId, 10).messages;
  expect(JSON.parse(row!.contentJson)).toMatchObject([{ id: message.message_id, role: "assistant", content: "partial" }]);
  expect(JSON.parse(row!.terminal!)).toMatchObject({ status: "failed", error: "upstream error" });
  expect(sqlite.query("SELECT seq FROM message_frames WHERE run_id=?").all(ids.runId)).toEqual([]);
  threadRepository.deleteThread(ids.threadId);
});

test("migrating legacy text and interrupted arrays is idempotent and retains row identity", () => {
  const home = fs.mkdtempSync(path.join(process.env["ZORA_HOME"]!, "upgrade-"));
  const dir = path.join(home, "users/default/data");
  fs.mkdirSync(dir, { recursive: true });
  const db = new Database(path.join(dir, "zora.db"));
  db.exec(`
    CREATE TABLE runs(id TEXT PRIMARY KEY, run_seq INTEGER);
    CREATE TABLE threads(id TEXT PRIMARY KEY);
    CREATE TABLE messages(id TEXT PRIMARY KEY, thread_id TEXT, run_id TEXT, role TEXT, content_json TEXT, created_at INTEGER);
    CREATE UNIQUE INDEX uq_messages_run_id ON messages(run_id,id);
    INSERT INTO messages VALUES('u','t','r','user','{"text":"question","remote":true}',1);
    INSERT INTO messages VALUES('a','t','r','assistant','{"frames":[{"delta":"part "},{"delta":"two"}],"status":"interrupted"}',2);
  `);
  db.close();
  const proc = Bun.spawnSync([process.execPath, "-e", `
    import { sqlite, initDatabase } from "./src/database/db";
    initDatabase();
    console.log(JSON.stringify(sqlite.query("SELECT id, content_json, updated_at FROM messages ORDER BY rowid").all()));
  `], { cwd: path.resolve(import.meta.dir, ".."), env: { ...process.env, ZORA_HOME: home, ZORA_USER: "default" } });
  expect(proc.exitCode).toBe(0);
  const rows = JSON.parse(proc.stdout.toString());
  expect(JSON.parse(rows[0].content_json)).toMatchObject([{ id: "u", content: "question", metadata: { remote: true } }]);
  expect(JSON.parse(rows[1].content_json)).toMatchObject([{ id: "a", content: "part two", role: "assistant" }]);
  expect(rows[1].updated_at).toBe(2);
});
