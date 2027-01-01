import { EventSchema, MessageSchema } from "@ag-ui/core/schemas";
import { and, asc, count, desc, eq, gt, sql } from "drizzle-orm";
import { primaryMessage, toAgUi } from "../events/agui";
import type { ZoraEvent } from "../events/protocol";
import { reduceSurface } from "../events/surfaces";
import db from "./db";
import { messageFrames, messages, toolCalls } from "./schema";

type Frame = ReturnType<typeof toAgUi>;
type Row = typeof messages.$inferSelect;
type Surface = ReturnType<typeof reduceSurface>;
const frameOwner = (runId: string, id: string) =>
  and(eq(messageFrames.runId, runId), eq(messageFrames.messageId, id));
const messageOwner = (runId: string, id: string) => and(eq(messages.runId, runId), eq(messages.id, id));

function checkedFrame(json: string, runId: string, seq: number) {
  const frame = EventSchema.parse(JSON.parse(json));
  const owner = frame.type === "RUN_STARTED" || frame.type === "RUN_FINISHED" ? frame.runId : frame.metadata?.["runId"];
  if (owner !== runId || frame.metadata?.["seq"] !== seq) throw new Error("Invalid staged frame identity");
  return frame;
}

function ownerFor(event: ZoraEvent, frame: Frame) {
  const runId = event.run_id!;
  if (frame.type === "TEXT_MESSAGE_START" || frame.type === "TEXT_MESSAGE_CONTENT" ||
      frame.type === "TEXT_MESSAGE_END") return frame.messageId;
  if (frame.type === "TOOL_CALL_RESULT") {
    const result = db.select({ id: messages.id }).from(messages).where(and(
      messageOwner(runId, frame.messageId), eq(messages.role, "tool"),
      sql`json_extract(${messages.contentJson}, '$[0].toolCallId') = ${frame.toolCallId}`
    )).get();
    if (!result) throw new Error("Invalid tool result owner");
    return result.id;
  }
  if (event.type.startsWith("reasoning.")) {
    const row = db.select({ id: messages.id }).from(messages)
      .where(and(eq(messages.runId, runId), eq(messages.role, "assistant"), gt(messages.lastSeq, 0)))
      .orderBy(desc(messages.lastSeq)).limit(1).get();
    if (!row) throw new Error("Missing assistant for reasoning");
    return row.id;
  }
  if (frame.type === "ACTIVITY_SNAPSHOT" || frame.type === "ACTIVITY_DELTA") {
    if (!event.payload.tool_call_id || frame.messageId !== "a2ui-surface-" + event.payload.tool_call_id) {
      throw new Error("Invalid activity owner");
    }
  }
  if (event.payload?.tool_call_id) {
    const call = db.select({ id: toolCalls.messageId }).from(toolCalls)
      .where(and(eq(toolCalls.runId, runId), eq(toolCalls.id, event.payload.tool_call_id))).get();
    if (!call || (frame.type === "TOOL_CALL_START" && frame.parentMessageId !== call.id)) {
      throw new Error("Invalid tool owner");
    }
    return call.id;
  }
  return null;
}

/** Fold once at the terminal boundary, or on demand for an in-flight history page. */
export function projectRow(row: Row) {
  const saved = (JSON.parse(row.contentJson) as unknown[]).map(item => MessageSchema.parse(item));
  if (saved.length && (saved[0]!.id !== row.id || saved[0]!.role !== row.role)) {
    throw new Error("Invalid saved message identity");
  }
  const text: string[] = [];
  const reasoning = new Map<string, string[]>();
  const surfaces = new Map<string, Surface>();
  const calls = new Map<string, { name: string; args: string[] }>();
  let last = 0;
  const staged = db.select().from(messageFrames).where(frameOwner(row.runId, row.id))
    .orderBy(asc(messageFrames.seq)).all();
  if (!staged.length && !row.frameCount) return saved;
  for (const { seq, frameJson } of staged) {
    const frame = checkedFrame(frameJson, row.runId, seq);
    last = seq;
    switch (frame.type) {
      case "TEXT_MESSAGE_CONTENT":
        if (frame.messageId !== row.id) throw new Error("Invalid text owner");
        text.push(frame.delta);
        break;
      case "REASONING_MESSAGE_START":
        reasoning.set(frame.messageId, []);
        break;
      case "REASONING_MESSAGE_CONTENT": {
        const parts = reasoning.get(frame.messageId);
        if (!parts) throw new Error("Missing reasoning start");
        parts.push(frame.delta);
        break;
      }
      case "TOOL_CALL_START":
        calls.set(frame.toolCallId, { name: frame.toolCallName, args: [] });
        break;
      case "TOOL_CALL_ARGS": {
        const call = calls.get(frame.toolCallId);
        if (!call) throw new Error("Missing tool call start");
        call.args.push(frame.delta);
        break;
      }
      case "ACTIVITY_SNAPSHOT":
      case "ACTIVITY_DELTA":
        surfaces.set(frame.messageId, reduceSurface(surfaces.get(frame.messageId), frame));
        break;
    }
  }
  if (staged.length !== row.frameCount || last !== row.lastSeq) throw new Error("Incomplete staged message");
  if (row.role === "assistant") {
    const content = text.join("");
    const published = Array.from(calls, ([id, call]) => ({
      id, type: "function", function: { name: call.name, arguments: call.args.join("") }
    }));
    if (!content.trim() && !published.length && !reasoning.size && !saved.length) {
      // 正文为空的助手消息可能已持久化了整批调用，尚未发布第一条工具帧。
      // 保留消息主键供恢复或取消时关联，但不能向公开历史补写未发布的参数。
      const hasCalls = db.select({ id: toolCalls.id }).from(toolCalls)
        .where(and(eq(toolCalls.runId, row.runId), eq(toolCalls.messageId, row.id))).limit(1).get();
      if (!hasCalls) return [];
    }
    if (!saved.length) saved.push(primaryMessage(row.id, row.role, { text: content }));
    if (published.length) saved[0] = MessageSchema.parse({ ...saved[0], toolCalls: published });
  }
  for (const [id, chunks] of reasoning) {
    if (chunks.length) saved.push(MessageSchema.parse({ id, role: "reasoning", content: chunks.join("") }));
  }
  for (const [id, content] of surfaces) {
    saved.push(MessageSchema.parse({ id, role: "activity", activityType: "a2ui-surface", content }));
  }
  return saved;
}

/** Append in the caller's journal transaction. No text prefix is rewritten per token. */
function stageFrame(event: ZoraEvent, frame: Frame, encoded: string, restoring = false) {
  const runId = event.run_id!;
  const id = ownerFor(event, frame);
  if (frame.type === "TEXT_MESSAGE_START" && frame.role === "assistant" &&
      !(restoring && db.select({ id: messages.id }).from(messages).where(messageOwner(runId, frame.messageId)).get())) {
    db.insert(messages).values({
      id: frame.messageId, runId, threadId: event.thread_id!, role: "assistant",
      contentJson: "[]", createdAt: event.created_at, updatedAt: event.created_at
    }).run();
  }
  if (id !== null) {
    if (!id) throw new Error("Empty message ID");
    const row = db.select({ role: messages.role, seq: messages.lastSeq })
      .from(messages).where(messageOwner(runId, id)).get();
    if (!row || row.seq >= event.seq || (event.type.startsWith("message.") && row.role !== event.payload.role)) {
      throw new Error("Invalid message frame ownership or sequence");
    }
    if (frame.type === "TEXT_MESSAGE_START" && row.seq > 0) throw new Error("Duplicate message start");
    if (frame.type === "TEXT_MESSAGE_CONTENT" || frame.type === "TEXT_MESSAGE_END") {
      const boundary = db.select({ type: sql<string>`json_extract(${messageFrames.frameJson}, '$.type')` })
        .from(messageFrames).where(and(frameOwner(runId, id),
          sql`json_extract(${messageFrames.frameJson}, '$.type') LIKE 'TEXT_MESSAGE_%'`))
        .orderBy(desc(messageFrames.seq)).limit(1).get();
      if (!boundary || boundary.type === "TEXT_MESSAGE_END") throw new Error("No open text message");
    }
    if (frame.type === "REASONING_MESSAGE_CONTENT" || frame.type === "REASONING_MESSAGE_END" ||
        frame.type === "TOOL_CALL_ARGS" || frame.type === "TOOL_CALL_END") {
      const previous = db.select({ json: messageFrames.frameJson }).from(messageFrames)
        .where(frameOwner(runId, id)).orderBy(desc(messageFrames.seq)).limit(1).get();
      const last = previous && JSON.parse(previous.json);
      const valid = frame.type === "TOOL_CALL_ARGS" || frame.type === "TOOL_CALL_END"
        ? last?.toolCallId === frame.toolCallId && ["TOOL_CALL_START", "TOOL_CALL_ARGS"].includes(last.type)
        : last?.messageId === frame.messageId && ["REASONING_MESSAGE_START", "REASONING_MESSAGE_CONTENT"].includes(last.type);
      if (!valid) throw new Error("No matching open stream");
    }
    if (frame.type === "ACTIVITY_SNAPSHOT" || frame.type === "ACTIVITY_DELTA") {
      const prior = db.select().from(messageFrames).where(and(frameOwner(runId, id),
        sql`json_extract(${messageFrames.frameJson}, '$.messageId') = ${frame.messageId}`))
        .orderBy(asc(messageFrames.seq)).all();
      let surface: Surface | undefined;
      for (const row of prior) {
        const previous = checkedFrame(row.frameJson, runId, row.seq);
        if (previous.type === "ACTIVITY_SNAPSHOT" || previous.type === "ACTIVITY_DELTA") {
          surface = reduceSurface(surface, previous);
        }
      }
      reduceSurface(surface, frame);
    }
    db.update(messages).set({
      frameCount: sql`${messages.frameCount} + 1`, lastSeq: event.seq, updatedAt: event.created_at
    }).where(messageOwner(runId, id)).run();
  }
  db.insert(messageFrames).values({ runId, seq: event.seq, messageId: id, frameJson: encoded }).run();
}

/** Rebuild missing staging before hydration or terminal folding. The journal remains read-only. */
export function restoreStaging(runId: string, expected: number, journal: () => ZoraEvent[]) {
  const staged = db.select({ n: count(), last: sql<number>`coalesce(max(${messageFrames.seq}),0)` })
    .from(messageFrames).where(eq(messageFrames.runId, runId)).get()!;
  if (staged.n === expected && staged.last === expected) return;
  const history = journal();
  if (history.length !== expected || history.some((item, index) => item.seq !== index + 1)) {
    throw new Error("Incomplete event journal");
  }
  db.delete(messageFrames).where(eq(messageFrames.runId, runId)).run();
  db.update(messages).set({ frameCount: 0, lastSeq: 0 }).where(eq(messages.runId, runId)).run();
  for (const item of history) {
    const saved = toAgUi(item);
    stageFrame(item, saved, JSON.stringify(saved), true);
  }
}

/** The final message arrays and staging cleanup share the terminal event transaction. */
export function appendFrame(event: ZoraEvent, frame: Frame, encoded: string, journal: () => ZoraEvent[]) {
  const runId = event.run_id!;
  const terminal = frame.type === "RUN_FINISHED" || frame.type === "RUN_ERROR";
  if (terminal) restoreStaging(runId, event.seq - 1, journal);
  stageFrame(event, frame, encoded);
  if (!terminal) return;
  const rows = db.select().from(messages).where(eq(messages.runId, runId)).all();
  const final = rows.map(row => ({ row, content: projectRow(row) }));
  for (const { row, content } of final) {
    if (!content.length) db.delete(messages).where(messageOwner(runId, row.id)).run();
    else db.update(messages).set({ contentJson: JSON.stringify(content), updatedAt: event.created_at })
      .where(messageOwner(runId, row.id)).run();
  }
  db.delete(messageFrames).where(eq(messageFrames.runId, runId)).run();
}
