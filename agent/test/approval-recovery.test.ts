import { expect, spyOn, test } from "bun:test";
import { EventBus } from "../src/events/bus";
import { AgentRunner, InvalidRunCommand } from "../src/agent/runner";
import { runStore, threadStore } from "../src/agent/run/store";
import { sqlite } from "../src/database/db";
import {
  approvalRepository,
  eventRepository,
  messageRepository,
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
    await expect(runner.resolveApproval(approvalId, "approved")).rejects.toThrow(InvalidRunCommand);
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
  let accepted = 0;
  const onResolved = () => { accepted++; };
  try {
    await expect(runner.resolveApproval(approvalId, "approved", onResolved)).rejects.toThrow();
  } finally {
    sqlite.run("DROP TRIGGER reject_approval_audit");
  }

  expect(accepted).toBe(0);
  expect(delivered).toEqual([]);
  expect(state.status).toBe("waiting_for_approval");
  expect(state.pendingApprovalId).toBe(approvalId);
  expect(state.pendingToolCall).toBeDefined();
  expect(approvalRepository.getPendingApprovals().some(a => a.id === approvalId)).toBe(true);
  expect(runRepository.getRun(state.id)?.status).toBe("waiting_for_approval");
  expect(eventRepository.getEventsForRun(state.id)).toEqual(before);

  await runner.resolveApproval(approvalId, "denied", onResolved);
  expect(accepted).toBe(1);
  expect(state.status).toBe("completed");
  expect(delivered).not.toContain("tool.started");
  const resolved = eventRepository.getEventsForRun(state.id).filter(e => e.type === "approval.resolved");
  expect(resolved).toHaveLength(1);
  expect(resolved[0]!.seq).toBe(before.at(-1)!.seq + 1);
  expect(delivered.filter(t => t === "tool.denied")).toHaveLength(1);
});

test("restart preserves approval identity and interrupts abandoned runs without reordering threads", async () => {
  const { runner, state, approvalId } = await pendingRun();
  const toolCallId = state.pendingToolCall!.id;
  // 模拟升级前已写入数据库、仍在等待审批的工具调用。
  sqlite.run("UPDATE tool_calls SET tool_name='shell.run' WHERE id=?", [toolCallId]);
  const foreign = runner.createRun({ input: [{ type: "text", text: "abandoned" }] });
  runStore.setStatus(foreign.id, "running");
  const lastActivity = threadStore.get(foreign.threadId)!.updatedAt;
  const active = runRepository.getActiveRuns().filter(r => r.id === state.id || r.id === foreign.id);
  const activeSpy = spyOn(runRepository, "getActiveRuns").mockReturnValue(active);
  runStore.delete(state.id);
  runStore.delete(foreign.id);
  const fresh = new AgentRunner({ events: new EventBus() });
  try {
    fresh.recoverInterruptedRuns();
  } finally {
    activeSpy.mockRestore();
  }
  expect(threadStore.get(foreign.threadId)!.updatedAt).toBe(lastActivity);
  expect(runRepository.getRun(foreign.id)?.status).toBe("cancelled");
  expect(eventRepository.getEventsForRun(foreign.id).at(-1)).toMatchObject({
    type: "run.cancelled", payload: { reason: "interrupted" }
  });
  const hydrated = fresh.getRun(state.id)!;
  expect(hydrated.threadId).toBe(state.threadId);
  expect(hydrated.pendingApprovalId).toBe(approvalId);
  expect(hydrated.pendingToolCall?.id).toBe(toolCallId);
  expect(hydrated.pendingToolCall?.toolName).toBe("shell_run");
  expect(() => fresh.createRun({ threadId: state.threadId, input: state.input })).toThrow("THREAD_BUSY");
  await fresh.resolveApproval(approvalId, "denied");
  const replay = eventRepository.getEventsForRun(state.id);
  expect(replay.filter(e => e.type === "run.started")).toHaveLength(1);
  expect(replay.filter(e => e.type === "step.finished" && e.payload.step_name === "task_route")).toHaveLength(1);
  expect(replay.filter(e => e.type === "message.started" && e.payload.role === "user")).toHaveLength(1);
  expect(replay.find(e => e.type === "approval.resolved")?.payload).toMatchObject({
    approval_id: approvalId, tool_call_id: toolCallId, decision: "denied"
  });
  expect(replay.every(e => e.trace_id === state.traceId && e.thread_id === state.threadId)).toBe(true);
  expect(hydrated.status).toBe("completed");
  fresh.deleteThread(state.threadId);
  fresh.deleteThread(foreign.threadId);
});

test("deleting a thread awaiting approval cancels its run and clears both stores", async () => {
  const { events, runner, state, approvalId } = await pendingRun();
  const delivered: string[] = [];
  events.subscribe(event => { delivered.push(event.type); });
  expect(runner.deleteThread(state.threadId)).toBe(true);
  expect(delivered).toEqual(["approval.resolved", "run.cancelled"]);
  expect(runner.getRun(state.id)).toBeUndefined();
  expect(runRepository.getRun(state.id)).toBeNull();
  expect(approvalRepository.getPendingApprovals().some(a => a.id === approvalId)).toBe(false);
  await expect(runner.resolveApproval(approvalId, "approved")).rejects.toThrow(InvalidRunCommand);
});

test("pausing during input commits one user message before resuming", async () => {
  const events = new EventBus();
  const runner = new AgentRunner({ events });
  const state = runner.createRun({ input: [{ type: "text", text: "read package.json" }] });
  events.subscribe(event => {
    if (event.type === "message.started" && event.payload.role === "user") runner.pauseRun(state.id);
  });
  await runner.startRun(state.id);
  expect(state.status).toBe("paused");
  expect(messageRepository.getMessagesForRun(state.id).map(m => m.role)).toEqual(["user"]);
  await runner.resumeRun(state.id);
  expect(state.status).toBe("completed");
  const replay = eventRepository.getEventsForRun(state.id);
  expect(replay.filter(e => e.type === "run.paused")).toHaveLength(1);
  expect(replay.filter(e => e.type === "run.started")).toHaveLength(1);
  expect(replay.filter(e => e.type === "step.finished" && e.payload.step_name === "task_route")).toHaveLength(1);
  expect(replay.filter(e => e.type === "message.completed" && e.payload.role === "user")).toHaveLength(1);
  expect(replay.filter(e => e.type === "tool.started")).toHaveLength(1);
});

for (const stage of ["run.started", "message.started", "model.started", "tool.requested"] as const) {
  test(`cancel at ${stage} is terminal for this execution`, async () => {
    const events = new EventBus();
    const runner = new AgentRunner({ events });
    const state = runner.createRun({ input: [{ type: "text", text: "run echo cancel" }] });
    events.subscribe(event => {
      if (event.type === stage) runner.cancelRun(state.id);
    });
    await runner.startRun(state.id);
    const replay = eventRepository.getEventsForRun(state.id);
    expect(messageRepository.getMessagesForThread(state.threadId).filter(m => m.role === "user"))
      .toMatchObject([{ runId: state.id, content: "run echo cancel" }]);
    expect(replay.at(-1)?.type).toBe("run.cancelled");
    expect(replay.filter(e => e.type === "run.cancelled")).toHaveLength(1);
    expect(replay.some(e => e.type === "approval.requested" || e.type === "tool.started")).toBe(false);
    expect(threadStore.get(state.threadId)?.activeRunId).toBeNull();
  });
}

test("immediate pause and resume cannot dispatch an approved request twice", async () => {
  const { runner, state, events, approvalId } = await pendingRun();
  const callId = state.pendingToolCall!.id;
  events.subscribe(async event => {
    if (event.type === "approval.resolved") {
      runner.pauseRun(state.id);
      await runner.resumeRun(state.id);
    }
  });
  await runner.resolveApproval(approvalId, "approved");
  const replay = eventRepository.getEventsForRun(state.id);
  expect(state.status).toBe("completed");
  expect(replay.filter(e => e.type === "tool.started" && e.payload.tool_call_id === callId)).toHaveLength(1);
  expect(replay.filter(e => e.type === "tool.completed" && e.payload.tool_call_id === callId)).toHaveLength(1);
  expect(replay.filter(e => e.type === "run.completed")).toHaveLength(1);
  expect(replay.at(-1)?.type).toBe("run.completed");
});
