import { describe, expect, test } from "bun:test";
import { EventBus } from "../src/events/bus";
import { AgentRunner } from "../src/agent/runner";
import { runStore, threadStore } from "../src/agent/run/store";
import { contextBuilder } from "../src/agent/context/context-builder";
import { eventRepository, messageRepository, runRepository } from "../src/database/repository";
import type { ZoraEvent } from "../src/events/protocol";

const uuidV4 = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;

describe("agent execution trace", () => {
  test("links run, step, model, tool, and DB replay via trace_id and parent_event_id", async () => {
    const events = new EventBus();
    const collected: ZoraEvent[] = [];
    events.subscribe((e) => {
      collected.push(e);
    });
    const runner = new AgentRunner({ events, eventDelayMs: 0 });

    const run = runner.createRun({
      input: [{ type: "text", text: "read package.json" }]
    });
    await runner.startRun(run.id);

    expect(run.threadId).toMatch(uuidV4);
    expect(run.id).toMatch(uuidV4);
    expect(collected.slice(0, 4).map(e => e.type)).toEqual([
      "run.started", "message.started", "message.delta", "message.completed"
    ]);
    expect(new Set(collected.map(e => e.event_id)).size).toBe(collected.length);
    expect(collected.map(e => e.seq)).toEqual(collected.map((_, i) => i + 1));
    for (const event of collected) {
      expect(event.run_id).toBe(run.id);
      expect(event.thread_id).toBe(run.threadId);
      expect(event.event_id).toMatch(uuidV4);
    }
    const stored = messageRepository.getMessagesForRun(run.id);
    for (const message of stored) {
      expect(message.id).toMatch(uuidV4);
      const messageEvents = collected.filter(e => e.payload.message_id === message.id);
      expect(messageEvents.length).toBeGreaterThan(0);
      if (message.role !== "tool") {
        const visible = messageEvents.filter(e => e.type === "message.delta");
        expect(visible.map(e => e.payload.delta).join("")).toBe(message.content);
      }
    }
    const request = collected.find(e => e.type === "tool.requested")!;
    expect(request.payload.tool_call_id).toMatch(uuidV4);
    expect(stored.find(message => message.id === request.payload.message_id)?.role).toBe("assistant");

    const started = collected.find((e) => e.type === "run.started");
    expect(started).toBeDefined();
    expect(started!.trace_id).toBeString();
    expect(started!.parent_event_id).toBeUndefined();

    const traceId = started!.trace_id!;
    // Every event in the turn carries the same trace_id
    for (const evt of collected) {
      expect(evt.trace_id).toBe(traceId);
    }

    // Step span: step.finished links to step.started and records duration_ms
    const stepStart = collected.find((e) => e.type === "step.started");
    const stepEnd = collected.find((e) => e.type === "step.finished");
    expect(stepStart).toBeDefined();
    expect(stepEnd).toBeDefined();
    expect(stepStart!.parent_event_id).toBe(started!.event_id);
    expect(stepEnd!.parent_event_id).toBe(stepStart!.event_id);
    expect((stepEnd!.payload as Record<string, unknown>)["duration_ms"]).toBeNumber();

    // Model span: model.completed links to model.started and includes duration_ms + ttft_ms
    const modelStart = collected.find((e) => e.type === "model.started");
    const modelEnd = collected.find((e) => e.type === "model.completed");
    expect(modelStart).toBeDefined();
    expect(modelEnd).toBeDefined();
    expect(modelStart!.parent_event_id).toBe(started!.event_id);
    expect(modelEnd!.parent_event_id).toBe(modelStart!.event_id);
    const modelPayload = modelEnd!.payload as Record<string, unknown>;
    expect(modelPayload["duration_ms"]).toBeNumber();
    expect(modelPayload["ttft_ms"]).toBeNumber();

    // Message events inside the model turn point to model.started
    const msgEnd = collected.find(
      (e) =>
        e.type === "message.completed" &&
        (e.payload as Record<string, unknown>)["role"] === "assistant"
    );
    expect(msgEnd?.parent_event_id).toBe(modelStart!.event_id);

    // Run completed includes total duration_ms
    const completed = collected.find((e) => e.type === "run.completed");
    expect(completed).toBeDefined();
    expect((completed!.payload as Record<string, unknown>)["duration_ms"]).toBeNumber();

    // Replay from SQLite preserves trace_id and parent_event_id
    const replayed = eventRepository.getEventsForRun(run.id);
    expect(replayed.length).toBe(collected.length);
    for (let i = 0; i < collected.length; i++) {
      expect(replayed[i]!.trace_id).toBe(collected[i]!.trace_id);
      expect(replayed[i]!.parent_event_id).toBe(collected[i]!.parent_event_id);
    }

    // Each turn in a thread starts a new trace and a new sequence.
    const prevCount = collected.length;
    const next = runner.createRun({
      threadId: run.threadId,
      input: [{ type: "text", text: "你好" }]
    });
    expect(next.id).not.toBe(run.id);
    await runner.startRun(next.id);
    const secondTurnEvents = collected.slice(prevCount);
    const secondStarted = secondTurnEvents.find((e) => e.type === "run.started");
    expect(secondStarted).toMatchObject({ seq: 1, run_id: next.id, thread_id: run.threadId });
    expect(secondStarted?.trace_id).toBeString();
    expect(secondStarted?.trace_id).not.toBe(traceId);
  });


  test("a thread preserves conversation history without reusing execution state", async () => {
    const events = new EventBus();
    const runner = new AgentRunner({ events });
    const input = [{ type: "text", text: "你好，请记住我的名字是小青" }] as const;
    const first = runner.createRun({ input: [...input], modelId: "mock-backend" });
    const threadId = first.threadId;
    const completed: string[] = [];
    events.subscribe(event => {
      if (event.type !== "message.completed") return;
      const saved = messageRepository.getMessagesForRun(event.run_id!);
      completed.push(saved.at(-1)!.id);
    });
    expect(() => runner.createRun({ threadId, input: [...input] })).toThrow("THREAD_BUSY");
    expect(() => runner.createRun({ runId: first.id, input: [...input] })).toThrow("RUN_ALREADY_EXISTS");
    await runner.startRun(first.id);
    await expect(runner.startRun(first.id)).rejects.toThrow("RUN_ALREADY_STARTED");
    const firstMessages = messageRepository.getMessagesForRun(first.id);
    expect(completed).toEqual(firstMessages.map(m => m.id));
    expect(firstMessages.map(m => m.role)).toEqual(["user", "assistant"]);
    runStore.delete(first.id);
    expect(() => runner.createRun({ runId: first.id, threadId, input: [...input] }))
      .toThrow("RUN_ALREADY_EXISTS");

    const second = runner.createRun({ threadId, input: [{ type: "text", text: "我叫什么？" }] });
    expect(second.id).not.toBe(first.id);
    expect(second.modelId).toBe("mock-backend");
    expect(second.counters.steps).toBe(0);
    expect(second.observations).toEqual([]);
    expect(second.messages.slice(0, 2)).toEqual(firstMessages);
    const context = contextBuilder.build(second, undefined, { enableMemoryRecall: false });
    expect(context.messages.map(m => m.content)).toContain(input[0].text);
    await runner.startRun(second.id);
    expect(eventRepository.getEventsForRun(second.id)[0]?.seq).toBe(1);
    expect(messageRepository.getMessagesForRun(first.id)).toEqual(firstMessages);
    expect(runRepository.getRuns(threadId).map(r => r.id)).toEqual([second.id, first.id]);
    const all = messageRepository.getMessagesForThread(threadId);
    expect(all.map(m => m.runId)).toEqual([first.id, first.id, second.id, second.id]);
    expect(completed).toEqual(all.map(m => m.id));
    const isolated = runner.createRun({ input: [{ type: "text", text: "另一段对话" }] });
    expect(isolated.messages).toHaveLength(1);
    expect(runner.deleteThread(threadId)).toBe(true);
    expect(runner.getRun(second.id)).toBeUndefined();
    expect(threadStore.get(threadId)).toBeNull();
    expect(runRepository.getRuns(threadId)).toEqual([]);
    expect(eventRepository.getEventsForRun(first.id)).toEqual([]);
    expect(runner.getRun(isolated.id)).toBe(isolated);
    runner.deleteThread(isolated.threadId);
  });
});
