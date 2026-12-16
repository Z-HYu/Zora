import { describe, expect, test } from "bun:test";
import { EventBus } from "../src/agent/events";
import { AgentRunner } from "../src/agent/runner";
import { eventRepository } from "../src/database/repository";
import type { ZoraEvent } from "../src/events/protocol";

describe("agent execution trace", () => {
  test("links run, step, model, tool, and DB replay via trace_id and parent_event_id", async () => {
    const events = new EventBus();
    const collected: ZoraEvent[] = [];
    events.subscribe((e) => {
      collected.push(e);
    });
    const runner = new AgentRunner({ events, eventDelayMs: 0 });

    const run = runner.createRun({
      input: [{ type: "text", text: "读取 package.json 看一下" }]
    });
    await runner.startRun(run.id);

    expect(collected.length).toBeGreaterThan(0);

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

    // Second turn on the same run gets a new trace_id
    const prevCount = collected.length;
    runner.createRun({
      runId: run.id,
      input: [{ type: "text", text: "你好" }]
    });
    await runner.startRun(run.id);
    const secondTurnEvents = collected.slice(prevCount);
    const secondStarted = secondTurnEvents.find((e) => e.type === "run.started");
    expect(secondStarted?.trace_id).toBeString();
    expect(secondStarted?.trace_id).not.toBe(traceId);
  });
});
