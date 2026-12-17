import { expect, test, describe, beforeAll } from "bun:test";
import { initDatabase } from "../src/database/db";
import { runRepository, messageRepository, eventRepository, auditRepository } from "../src/database/repository";
import { RunStore } from "../src/agent/store";
import type { ZoraEvent } from "../src/events/protocol";

describe("Database Repositories", () => {
  beforeAll(() => {
    initDatabase();
  });

  test("Run Repository Operations", () => {
    const runId = `test_run_${Math.random().toString(36).substring(2, 9)}`;
    const title = "测试任务: '清除无用文件'";
    const input = [{ type: "text", text: "清除无用文件" }];

    // 1. Create a run
    runRepository.createRun(runId, "device_local", title, input);

    // 2. Fetch runs and verify insertion
    const runs = runRepository.getRuns();
    const insertedRun = runs.find(r => r.id === runId);
    expect(insertedRun).toBeDefined();
    expect(insertedRun!.title).toBe(title);
    expect(insertedRun!.status).toBe("running");
    expect(insertedRun!.deviceId).toBe("device_local");
    expect(insertedRun!.input).toEqual(input);

    // 3. Update status
    runRepository.updateRunStatus(runId, "completed");
    const updatedRuns = runRepository.getRuns();
    const updatedRun = updatedRuns.find(r => r.id === runId);
    expect(updatedRun!.status).toBe("completed");
  });

  test("Message Repository Operations", () => {
    const runId = `test_run_${Math.random().toString(36).substring(2, 9)}`;
    const msgId = `test_msg_${Math.random().toString(36).substring(2, 9)}`;
    
    // First insert a parent run to satisfy foreign key (if strict, though SQLite default FK is often off unless explicitly enabled, let's keep it clean)
    runRepository.createRun(runId, "device_local", "Parent Run for Message", []);
    
    messageRepository.addMessage(msgId, runId, "assistant", { text: "Hello from assistant" });
    
    // Check if we can add without throwing.
    // In our repository.ts, we don't have getMessages, but we can verify it doesn't crash on insert.
    expect(true).toBe(true);
  });

  test("Event Repository Operations", () => {
    const runId = `test_run_${Math.random().toString(36).substring(2, 9)}`;
    runRepository.createRun(runId, "device_local", "Parent Run for Events", []);

    const event1: ZoraEvent = {
      schema_version: "zora.event.v1",
      event_id: `evt_test_1_${Math.random().toString(36).substring(2, 9)}`,
      type: "run.started",
      run_id: runId,
      seq: 1,
      created_at: Date.now(),
      source: "system",
      scope: "local",
      payload: { status: "running" }
    };

    const event2: ZoraEvent = {
      schema_version: "zora.event.v1",
      event_id: `evt_test_2_${Math.random().toString(36).substring(2, 9)}`,
      type: "message.delta",
      run_id: runId,
      seq: 2,
      created_at: Date.now(),
      source: "agent",
      scope: "local",
      payload: { delta: "Executing task..." }
    };

    // Add events
    eventRepository.addEvent(event1);
    eventRepository.addEvent(event2);

    // Fetch and check order
    const events = eventRepository.getEventsForRun(runId, 0);
    expect(events.length).toBe(2);
    expect(events[0]?.event_id).toBe(event1.event_id);
    expect(events[1]?.event_id).toBe(event2.event_id);
    expect(events[0]?.seq).toBe(1);
    expect(events[1]?.seq).toBe(2);

    // Test fromSeq filtering
    const filteredEvents = eventRepository.getEventsForRun(runId, 2);
    expect(filteredEvents.length).toBe(1);
    expect(filteredEvents[0]?.event_id).toBe(event2.event_id);
  });

  test("Audit Repository Operations", () => {
    const runId = `test_run_${Math.random().toString(36).substring(2, 9)}`;
    
    // Add audit event
    auditRepository.addAuditEvent(runId, "user_local", "run.create", { meta: "some meta" });
    
    // Verify execution completes without error
    expect(true).toBe(true);
  });

  test("RunStore persists and hydrates privacyMode across cold restart and follow-up turns", () => {
    const store1 = new RunStore();
    const runId = `test_priv_${Math.random().toString(36).substring(2, 9)}`;

    // 1. Create with allow_cloud and hydrate into a fresh RunStore (cold restart)
    store1.create({
      runId,
      input: [{ type: "text", text: "hi" }],
      privacyMode: "allow_cloud"
    });
    const hydrated = new RunStore().hydrateFromDb(runId);
    expect(hydrated).not.toBeNull();
    expect(hydrated!.privacyMode).toBe("allow_cloud");
    expect(runRepository.getRun(runId)?.privacyMode).toBe("allow_cloud");

    // 2. Simulate legacy row stuck at local_only, then continue with allow_cloud
    const legacyRunId = `test_legacy_${Math.random().toString(36).substring(2, 9)}`;
    runRepository.createRun(
      legacyRunId,
      "device_local",
      "legacy chat",
      [{ type: "text", text: "old msg" }],
      undefined,
      "local_only"
    );
    const continued = new RunStore().create({
      runId: legacyRunId,
      input: [{ type: "text", text: "follow up" }],
      privacyMode: "allow_cloud"
    });
    expect(continued.privacyMode).toBe("allow_cloud");
    expect(runRepository.getRun(legacyRunId)?.privacyMode).toBe("allow_cloud");

    // 3. Follow-up without privacyMode keeps existing policy; explicit local_only tightens it
    const kept = new RunStore().create({
      runId: legacyRunId,
      input: [{ type: "text", text: "no privacy arg" }]
    });
    expect(kept.privacyMode).toBe("allow_cloud");
    expect(runRepository.getRun(legacyRunId)?.privacyMode).toBe("allow_cloud");

    const tightened = new RunStore().create({
      runId: legacyRunId,
      input: [{ type: "text", text: "lock down" }],
      privacyMode: "local_only"
    });
    expect(tightened.privacyMode).toBe("local_only");
    expect(runRepository.getRun(legacyRunId)?.privacyMode).toBe("local_only");
  });
});
