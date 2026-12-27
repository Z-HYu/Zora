import { expect, spyOn, test } from "bun:test";
import { compactMessages } from "../src/agent/context/compactor";
import { EventBus } from "../src/events/bus";
import { AgentRunner } from "../src/agent/runner";
import { runStore, threadStore } from "../src/agent/run/store";
import { messageRepository } from "../src/database/repository";
import { modelRouter } from "../src/models/router";
import type { ModelBackend, ModelMessage } from "../src/models/types";

test("stop commits only visible text before notification and the next turn receives it once", async () => {
  const events = new EventBus();
  const runner = new AgentRunner({ events });
  const requests: ModelMessage[][] = [];
  const partial = "def greet(name):\n    return ";
  const backend: ModelBackend = {
    id: "mock-backend", name: "mock", type: "mock",
    async *generateStream(request) {
      requests.push(request.messages);
      if (requests.length === 1) {
        yield { reasoning: "private reasoning", done: false };
        yield { text: "def greet(name):\n", done: false };
        yield { text: "    return ", done: false };
        yield { text: "never delivered", done: true };
      } else {
        yield { text: "'Hello '", done: false };
        yield { text: " + name", done: true };
      }
    }
  };
  const spy = spyOn(modelRouter, "getBackend").mockReturnValue(backend);
  try {
    const first = runner.createRun({
      modelId: backend.id, input: [{ type: "text", text: "写一个 Python 问候函数" }]
    });
    let messageId: string | undefined;
    let atCancellation: unknown;
    const frames: { seq: number; created_at: number; delta: string }[] = [];
    events.subscribe(async event => {
      const payload = event.payload as Record<string, unknown>;
      if (event.type === "message.delta" && payload["role"] === "assistant") {
        frames.push({ seq: event.seq, created_at: event.created_at, delta: payload["delta"] as string });
      }
      if (event.run_id !== first.id) return;
      if (event.type === "message.delta" && payload["delta"] === "    return ") {
        messageId = payload["message_id"] as string;
        await runner.cancelRun(first.id);
      }
      if (event.type === "run.cancelled") {
        atCancellation = {
          messageId: payload["interrupted_message_id"],
          row: messageRepository.getMessagesForRun(first.id).at(-1)
        };
      }
    });
    await runner.startRun(first.id);
    expect(first.status).toBe("cancelled");
    expect(messageId).toBeString();
    await runner.cancelRun(first.id);
    expect(frames.map(frame => frame.delta)).toEqual(["def greet(name):\n", "    return "]);
    const reply = { id: messageId, role: "assistant", content: partial, status: "interrupted" };
    expect(atCancellation).toMatchObject({ messageId, row: reply });
    expect(first.messages.at(-1)).toMatchObject(reply);
    runStore.delete(first.id);
    const page = threadStore.messages(first.threadId);
    expect(page.messages.map(m => m.role)).toEqual(["user", "assistant"]);
    expect(JSON.parse(page.messages[1]!.contentJson)).toMatchObject([
      { id: messageId, role: "assistant", content: partial },
      { role: "reasoning", content: "private reasoning" }
    ]);
    const offset = frames.length;
    const next = runner.createRun({
      threadId: first.threadId, modelId: backend.id, input: [{ type: "text", text: "继续写" }]
    });
    await runner.startRun(next.id);
    expect(next.status).toBe("completed");
    expect(requests).toHaveLength(2);
    expect(requests[1]![0]!.content).toContain("interrupted");
    expect(requests[1]!.filter(m => m.role === "assistant")).toEqual([{ role: "assistant", content: partial }]);
    expect(requests[1]!.at(-1)).toMatchObject({ role: "user", content: "继续写" });
    const completed = frames.slice(offset);
    expect(completed.map(frame => frame.delta)).toEqual(["'Hello '", " + name"]);
    expect(JSON.parse(threadStore.messages(first.threadId).messages.at(-1)!.contentJson))
      .toMatchObject([{ role: "assistant", content: "'Hello ' + name" }]);
    expect(messageRepository.getMessagesForRun(next.id).at(-1))
      .toMatchObject({ content: "'Hello ' + name" });
  } finally {
    spy.mockRestore();
  }
});

test("compaction retains the interrupted suffix beside the continuation request", () => {
  const result = compactMessages([
    { id: "u", role: "user", content: "Write a story", createdAt: 1 },
    { id: "a", role: "assistant", content: "the beginning ".repeat(500) + "at the door",
      status: "interrupted", createdAt: 2 },
    { id: "u2", role: "user", content: "继续写", createdAt: 3 }
  ], { messageBudgetTokens: 512 });
  expect(result.afterTokens).toBeLessThanOrEqual(512);
  expect(result.messages.at(-2)?.content.endsWith("at the door")).toBeTrue();
  expect(result.messages.at(-1)?.content).toBe("继续写");
});

for (const stage of ["message.started", "message.completed"]) {
  test(`stop at assistant ${stage} creates no empty or duplicate interrupted reply`, async () => {
    const events = new EventBus();
    const runner = new AgentRunner({ events });
    const state = runner.createRun({
      modelId: "mock-backend", input: [{ type: "text", text: "Tell a short story" }]
    });
    events.subscribe(async event => {
      if (event.type === stage && (event.payload as { role: string }).role === "assistant") {
        await runner.cancelRun(state.id);
      }
    });
    await runner.startRun(state.id);
    expect(state.status).toBe("cancelled");
    const rows = threadStore.messages(state.threadId).messages;
    expect(rows.map(row => row.role)).toEqual(stage === "message.started" ? ["user"] : ["user", "assistant"]);
    expect(rows.some(row => JSON.parse(row.contentJson).status === "interrupted")).toBeFalse();
  });
}
