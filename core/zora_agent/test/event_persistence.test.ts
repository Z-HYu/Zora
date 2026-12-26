import { expect, test } from "bun:test";
import { EventBus } from "../src/agent/events";
import { sqlite } from "../src/database/db";
import { eventRepository, runRepository, threadRepository } from "../src/database/repository";

function createRun() {
  const runId = crypto.randomUUID();
  const threadId = threadRepository.createThread(crypto.randomUUID(), "Event persistence").id;
  runRepository.createRun(runId, threadId, "device_local", []);
  return runId;
}

for (const table of ["event_log", "audit_events"] as const) {
  test(`a failed ${table} insert rolls back a plain publication without consuming a sequence`, async () => {
    const runId = createRun();
    const bus = new EventBus();
    const first = await bus.publish("run.started", {}, { runId });
    const delivered: number[] = [];
    bus.subscribe(event => { delivered.push(event.seq); });

    sqlite.run(`CREATE TEMP TRIGGER reject_publish BEFORE INSERT ON ${table}
      WHEN NEW.run_id = '${runId}'
      BEGIN SELECT RAISE(ABORT, 'simulated insert failure'); END`);
    try {
      await expect(bus.publish("tool.started", {}, { runId })).rejects.toThrow("simulated insert failure");
    } finally {
      sqlite.run("DROP TRIGGER reject_publish");
    }

    const audits = () => sqlite.query("SELECT id FROM audit_events WHERE run_id=?").all(runId);
    expect(delivered).toEqual([]);
    expect(eventRepository.getEventsForRun(runId).map(e => e.event_id)).toEqual([first.event_id]);
    expect(audits()).toHaveLength(0);
    const retry = await bus.publish("tool.started", {}, { runId });
    expect(retry.seq).toBe(2);
    expect(delivered).toEqual([2]);
    expect(audits()).toHaveLength(1);
    expect(eventRepository.getEventsForRun(runId).map(e => e.seq)).toEqual([1, 2]);
  });
}

test("transient messages are delivered without advancing the durable run sequence", async () => {
  const runId = createRun();
  const bus = new EventBus();
  const delivered: number[] = [];
  bus.subscribe(event => { delivered.push(event.seq); });
  const message = { message_id: crypto.randomUUID(), role: "assistant" };
  await bus.publish("message.started", message, { runId });
  await bus.publish("message.delta", { ...message, delta: "transient" }, { runId, persist: false });
  await bus.publish("message.completed", message, { runId });
  expect(delivered).toEqual([1, 0, 2]);
  expect(eventRepository.getEventsForRun(runId).map(e => e.seq)).toEqual([1, 2]);
});

test("separate publishers resume the same run from its committed tail", async () => {
  const runId = createRun();
  const other = createRun();
  const first = new EventBus();
  const second = new EventBus();
  const message = { message_id: crypto.randomUUID(), role: "assistant" };
  const events = await Promise.all([
    first.publish("run.started", {}, { runId }),
    second.publish("message.started", message, { runId }),
    first.publish("run.started", {}, { runId: other }),
    first.publish("message.completed", message, { runId })
  ]);
  expect(events.map(e => e.seq)).toEqual([1, 2, 1, 3]);
  expect((await new EventBus().publish("run.completed", {}, { runId })).seq).toBe(4);
  expect(eventRepository.getEventsForRun(runId).map(e => e.seq)).toEqual([1, 2, 3, 4]);
});

test("state and subscribers observe the committed event and audit in order", async () => {
  const runId = createRun();
  const bus = new EventBus();
  const stages: string[] = [];
  bus.subscribe(event => {
    stages.push(`delivered:${event.seq}`);
  });
  await bus.publish("tool.started", {}, {
    runId,
    transition: {
      persist() {
        expect(sqlite.inTransaction).toBe(true);
        stages.push("persist");
      },
      apply() {
        expect(sqlite.inTransaction).toBe(false);
        expect(eventRepository.getEventsForRun(runId)).toHaveLength(1);
        expect(sqlite.query("SELECT id FROM audit_events WHERE run_id=?").all(runId)).toHaveLength(1);
        stages.push("apply");
      }
    }
  });
  expect(stages).toEqual(["persist", "apply", "delivered:1"]);
});

test("an outer transaction cannot cause delivery before its own commit", async () => {
  const runId = createRun();
  const bus = new EventBus();
  const delivered: number[] = [];
  bus.subscribe(event => { delivered.push(event.seq); });
  let publication: ReturnType<EventBus["publish"]>;
  sqlite.transaction(() => {
    publication = bus.publish("run.started", {}, { runId });
  })();
  await expect(publication!).rejects.toThrow("transaction");
  expect(delivered).toEqual([]);
  expect(eventRepository.getEventsForRun(runId)).toEqual([]);
});
