import { expect, test } from "bun:test";
import { EventBus } from "../src/agent/events";
import { AgentRunner } from "../src/agent/runner";
import { sqlite } from "../src/database/db";
import {
  approvalRepository,
  eventRepository,
  runRepository
} from "../src/database/repository";

async function pendingRun() {
  const events = new EventBus();
  const runner = new AgentRunner({ events });
  const state = runner.createRun({
    input: [{ type: "text", text: "run echo approval-recovery" }],
    privacyMode: "local_only"
  });
  await runner.startRun(state.id);
  expect(state.status).toBe("waiting_for_approval");
  return { events, runner, state, approvalId: state.pendingApprovalId! };
}

for (const decision of ["denied", "approved"] as const) {
  test(`R4 listener failures cannot interrupt ${decision} approval or allow duplicate dispatch`, async () => {
    const { events, runner, state, approvalId } = await pendingRun();
    const delivered: string[] = [];
    events.subscribe(event => {
      if (event.type === "approval.resolved") throw new Error("sync delivery error");
    });
    events.subscribe(async event => {
      if (event.type === "approval.resolved") throw new Error("async delivery error");
    });
    events.subscribe(event => { delivered.push(event.type); });

    const first = runner.resolveApproval(approvalId, decision);
    await expect(runner.resolveApproval(approvalId, "approved")).rejects.toThrow("No active run");
    await first;
    const status = decision === "denied" ? "denied" : "completed";
    expect(delivered.filter(t => t === "approval.resolved")).toHaveLength(1);
    expect(delivered.filter(t => t === "tool.started")).toHaveLength(decision === "denied" ? 0 : 1);
    expect(delivered.filter(t => /^tool\.(completed|failed|denied)$/.test(t))).toEqual([`tool.${status}`]);
    expect(state.messages.filter(m => m.role === "tool").map(m => m.toolStatus)).toEqual([status]);
    expect(state.status).toBe("completed");
    expect(state.pendingApprovalId).toBeUndefined();
    expect(state.pendingToolCall).toBeUndefined();
  });
}

test("R4 an audit write failure rolls back the whole decision and permits a safe retry", async () => {
  const { events, runner, state, approvalId } = await pendingRun();
  const before = eventRepository.getEventsForRun(state.id);
  const delivered: string[] = [];
  events.subscribe(event => { delivered.push(event.type); });
  // Fail the last write, after both the approval and event row have been updated.
  sqlite.run(`CREATE TEMP TRIGGER reject_approval_audit BEFORE INSERT ON audit_events
    WHEN NEW.event_type = 'approval.resolved'
    BEGIN SELECT RAISE(ABORT, 'simulated audit failure'); END`);
  try {
    await expect(runner.resolveApproval(approvalId, "approved")).rejects.toThrow();
  } finally {
    sqlite.run("DROP TRIGGER reject_approval_audit");
  }

  expect(delivered).toEqual([]);
  expect(state.status).toBe("waiting_for_approval");
  expect(state.pendingApprovalId).toBe(approvalId);
  expect(state.pendingToolCall).toBeDefined();
  expect(approvalRepository.getPendingApprovals().some(a => a.id === approvalId)).toBe(true);
  expect(runRepository.getRun(state.id)?.status).toBe("waiting_for_approval");
  expect(eventRepository.getEventsForRun(state.id)).toEqual(before);

  await runner.resolveApproval(approvalId, "denied");
  expect(state.status).toBe("completed");
  expect(delivered).not.toContain("tool.started");
  const resolved = eventRepository.getEventsForRun(state.id).filter(e => e.type === "approval.resolved");
  expect(resolved).toHaveLength(1);
  expect(resolved[0]!.seq).toBe(before.at(-1)!.seq + 1);
  expect(delivered.filter(t => t === "tool.denied")).toHaveLength(1);
});
