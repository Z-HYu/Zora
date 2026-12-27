import { afterEach, beforeEach, expect, test } from "bun:test";
import { AgentRunner } from "../src/agent/runner";
import { EventBus } from "../src/events/bus";
import { runStore } from "../src/agent/run/store";
import { classifyTaskHeuristic } from "../src/agent/routing/task-router";
import type { RunStatus } from "../src/agent/run/state";
import { sqlite } from "../src/database/db";
import { assertTestDatabase } from "../src/database/testHome";
import {
  approvalRepository,
  eventRepository,
  messageRepository,
  runRepository,
  threadRepository,
  toolCallRepository,
} from "../src/database/repository";
import { skillRegistry } from "../src/skills/registry";
import {
  cutoffFor,
  DELETE,
  managementRequest,
  PREVIEW,
  SELF_MANAGEMENT,
} from "../src/skills/selfManagementIntent";
import { skillMatcher } from "../src/skills/matcher";
import { createZoraEvent, type ZoraEvent } from "../src/events/protocol";
import { toolRegistry } from "../src/tools/registry";
import { capabilityResolver } from "../src/agent/context/prompt/capability-resolver";
import { getSecurityPolicy, setSecurityPolicy } from "../src/security/policy";

const threadIds = new Set<string>();
const examples = "清理1个月前的历史对话";
let runner: AgentRunner;
let seen: ZoraEvent[];
let bus: EventBus;
let removed: string[];
beforeEach(() => {
  assertTestDatabase(sqlite.filename);
  skillRegistry.scan();
  seen = [];
  bus = new EventBus();
  bus.subscribe((e) => {
    seen.push(e);
  });
  removed = [];
  runner = new AgentRunner({ events: bus, onHistoryRemoved: (ids) => removed.push(...ids) });
});
afterEach(() => {
  for (const id of threadIds) runner.deleteThread(id);
  threadIds.clear();
  skillRegistry.toggleSkill(SELF_MANAGEMENT, true);
});

function history(days: number, status: RunStatus = "completed", threadId?: string) {
  threadId ??= threadRepository.createThread(crypto.randomUUID(), "secret title").id;
  threadIds.add(threadId);
  const runId = crypto.randomUUID();
  const messageId = crypto.randomUUID();
  const when = Date.now() - days * 86400000;
  runRepository.createRun(runId, threadId, "device_local", []);
  eventRepository.addEvent(createZoraEvent("run.started", 1, { status: "running" }, { runId, threadId }));
  messageRepository.addMessage(messageId, runId, "user", { text: "secret text" });
  runRepository.updateRunStatus(runId, status);
  sqlite.run("UPDATE runs SET started_at=?,updated_at=? WHERE id=?", [when, when, runId]);
  sqlite.run("UPDATE threads SET updated_at=? WHERE id=?", [when, threadId]);
  return { threadId, runId, messageId };
}

function requestApproval({ runId, messageId }: ReturnType<typeof history>) {
  const callId = crypto.randomUUID();
  toolCallRepository.addToolCall(callId, runId, messageId, "file.read", {}, "low");
  approvalRepository.addApproval(crypto.randomUUID(), runId, callId, "review", {});
}

async function send(text = examples, options: { remote?: boolean; off?: boolean; threadId?: string } = {}) {
  const state = runner.createRun({
    input: [{ type: "text", text }],
    modelId: "mock-backend",
    remote: options.remote,
    skillSelection: options.off ? { mode: "off" } : undefined,
    threadId: options.threadId,
  });
  threadIds.add(state.threadId);
  await runner.startRun(state.id);
  return state;
}

test("screenshot command routes narrowly, including month-end, while questions and negations do not act", () => {
  expect(classifyTaskHeuristic(examples)).toMatchObject({
    intent: "execution",
    reason: "self_management",
    toolNames: [PREVIEW, DELETE],
  });
  expect(skillMatcher.match(examples)?.skillId).toBe(SELF_MANAGEMENT);
  expect(managementRequest("请帮我清理一个月以前的历史会话。")).toEqual({
    action: "delete",
    amount: 1,
    unit: "月",
  });
  expect(managementRequest("统计 30 天前的聊天记录")).toEqual({ action: "preview", amount: 30, unit: "天" });
  expect(managementRequest("清理1 2个月前的历史对话")).toEqual({ action: "clarify" });
  expect(cutoffFor(new Date(2024, 2, 31, 12), 1, "月")).toEqual(new Date(2024, 1, 29, 12));
  expect(cutoffFor(new Date(2024, 1, 29), 1, "年")).toEqual(new Date(2023, 1, 28));
  for (
    const text of [
      "你能清理1个月前的历史对话吗",
      "不要清理1个月前的历史对话",
      "如何删除30天前的聊天记录",
      "清理文件",
      "删除记忆",
      "清理1个月前的历史对话并删除文件",
    ]
  ) {
    expect(skillMatcher.match(text)?.skillId).not.toBe(SELF_MANAGEMENT);
  }
});

test("history questions explain the built-in skill without calling a tool or model", async () => {
  for (const question of ["你能清理1个月前的历史对话吗？", "如何删除30天前的聊天记录", "删除历史会话？"]) {
    const state = await send(question);
    expect(state.counters.toolCalls).toBe(0);
    expect(state.counters.modelCalls).toBe(0);
    expect(state.messages.at(-1)?.content).toContain("本机桌面确认");
  }
});

test("preview before approval, recheck recency, exclude active chats and keep independent data", async () => {
  const oldest = history(90);
  const old = history(70, "completed", oldest.threadId);
  const changed = history(60);
  const prior = history(75);
  const active = history(65, "running", prior.threadId);
  const paused = history(65, "paused");
  const pending = history(65);
  requestApproval(pending);
  const recent = history(1);
  const current = history(90);
  expect(runStore.hydrateFromDb(old.runId)?.runSeq).toBe(2);
  const state = await send(examples, { threadId: current.threadId });
  expect(state.id).not.toBe(current.runId);
  expect(state.runSeq).toBe(2);
  expect(state.status).toBe("waiting_for_approval");
  expect(state.counters.modelCalls).toBe(0);
  expect(state.pendingToolCall?.toolName).toBe(DELETE);
  expect(state.pendingToolCall?.input).toMatchObject({ count: 2 });
  const approval = seen.find((e) => e.type === "approval.requested")!;
  expect(approval.payload.summary).toContain("永久删除 2 条");
  expect(approval.payload.summary).toContain("无法撤销");
  expect(JSON.stringify(seen)).not.toContain("secret");
  expect(runRepository.getRun(old.runId)).not.toBeNull();
  threadRepository.renameThread(changed.threadId, "recently renamed");
  const late = history(65);
  const approvalId = state.pendingApprovalId!;
  await runner.resolveApproval(approvalId, "approved");
  expect(state.status).toBe("completed");
  expect(state.messages.at(-1)?.content).toContain("已永久删除 1 条");
  expect(state.messages.at(-1)?.content).toContain("跳过");
  expect(runRepository.getRun(old.runId)).toBeNull();
  expect(runRepository.getRun(oldest.runId)).toBeNull();
  expect(runStore.get(old.runId)).toBeUndefined();
  expect(removed).toEqual([old.threadId]);
  expect(() => runner.createRun({
    threadId: old.threadId, input: [{ type: "text", text: "delayed request" }]
  })).toThrow("THREAD_DELETED");
  expect(threadRepository.getThread(old.threadId)).toBeNull();
  expect(messageRepository.getMessagesForThread(old.threadId)).toHaveLength(0);
  for (const { runId } of [changed, prior, active, paused, pending, recent, current, late]) {
    expect(runRepository.getRun(runId)).not.toBeNull();
  }
  expect(seen.filter((e) => e.type === "run.started")).toHaveLength(1);
  expect(seen.filter((e) => e.type === "skill.completed")).toHaveLength(1);
  await expect(runner.resolveApproval(approvalId, "approved")).rejects.toThrow();
});

test("denial, disabled skill, remote control, vague scope and read-only prompts cannot remove history", async () => {
  const old = history(62);
  const state = await send();
  await runner.resolveApproval(state.pendingApprovalId!, "denied");
  expect(state.messages.at(-1)?.content).toContain("取消");
  expect(state.status).toBe("completed");
  for (const request of ["统计一个月前的对话", "清空聊天记录", "删除0天前的历史会话", "查看 Zora 状态"]) {
    const result = await send(request);
    expect(result.status).toBe("completed");
    expect(result.counters.modelCalls).toBe(0);
    expect(result.pendingApprovalId).toBeUndefined();
  }
  expect((await send(examples, { remote: true })).counters.toolCalls).toBe(0);
  expect((await send(examples, { off: true })).counters.toolCalls).toBe(0);
  skillRegistry.toggleSkill(SELF_MANAGEMENT, false);
  expect((await send()).counters.toolCalls).toBe(0);
  expect(runRepository.getRun(old.runId)).not.toBeNull();
  expect(seen.filter((e) => e.type === "approval.requested")).toHaveLength(1);
});

test("no candidates requires no approval, ordinary calls cannot forge an authorized plan", async () => {
  const state = await send("删除100年前的对话");
  expect(state.status).toBe("completed");
  expect(state.messages.at(-1)?.content).toContain("无需清理");
  expect(state.counters.toolCalls).toBe(1);
  expect(capabilityResolver.resolve(state).eligibleTools.some((t) => t.name === DELETE)).toBe(false);
  await expect(toolRegistry.getTool(DELETE)!.execute({ count: 1 })).rejects.toThrow();
});

test("a storage failure rolls back the entire deletion batch", async () => {
  const first = history(90);
  const second = history(85);
  const state = await send();
  sqlite.run(
    `CREATE TEMP TRIGGER prevent_history_drop BEFORE DELETE ON threads WHEN OLD.id='${second.threadId}' BEGIN SELECT RAISE(ABORT,'fail'); END`,
  );
  try {
    await runner.resolveApproval(state.pendingApprovalId!, "approved");
  } finally {
    sqlite.run("DROP TRIGGER prevent_history_drop");
  }
  expect(state.status).toBe("failed");
  expect(runRepository.getRun(first.runId)).not.toBeNull();
  expect(messageRepository.getMessagesForRun(first.runId)).toHaveLength(1);
  expect(runRepository.getRun(second.runId)).not.toBeNull();
  expect(sqlite.query("SELECT id FROM deleted_threads WHERE id IN (?, ?)").all(first.threadId, second.threadId))
    .toEqual([]);
  expect(removed).toEqual([]);
});

test("policy changed after preview prevents dispatch even with an approval", async () => {
  const old = history(90);
  const before = getSecurityPolicy();
  const state = await send();
  try {
    setSecurityPolicy({ denylist: [...before.denylist, DELETE] });
    await runner.resolveApproval(state.pendingApprovalId!, "approved");
    expect(state.status).toBe("failed");
    expect(runRepository.getRun(old.runId)).not.toBeNull();
    expect(removed).toEqual([]);
  } finally {
    setSecurityPolicy(before);
  }
});

test("a disabled skill revokes the pending batch immediately", async () => {
  const old = history(75);
  const state = await send();
  const approval = state.pendingApprovalId!;
  skillRegistry.toggleSkill(SELF_MANAGEMENT, false);
  await expect(runner.resolveApproval(approval, "approved")).rejects.toThrow();
  expect(state.status).toBe("cancelled");
  expect(runRepository.getRun(old.runId)).not.toBeNull();
  expect(removed).toEqual([]);
});

test("restart cancels interrupted runs but retains pending approvals, paused and live work", async () => {
  const stale = history(90, "running");
  const staleEmpty = history(90, "running");
  sqlite.run("DELETE FROM messages WHERE run_id=?", [staleEmpty.runId]);
  const waiting = history(90, "waiting_for_approval");
  requestApproval(waiting);
  const live = history(90, "running");
  runStore.hydrateFromDb(live.runId);
  const recent = history(1, "running");
  const paused = history(90, "paused");
  const unfinished = history(90, "running");
  const callId = crypto.randomUUID();
  toolCallRepository.addToolCall(callId, unfinished.runId, unfinished.messageId, "file.read", {}, "low");
  toolCallRepository.markToolCallRunning(callId);
  const before = threadRepository.getThread(stale.threadId)?.updatedAt;
  runner.recoverInterruptedRuns();
  expect(threadRepository.getThread(stale.threadId)?.updatedAt).toBe(before);
  expect(runRepository.getRun(waiting.runId)?.status).toBe("waiting_for_approval");
  expect(runRepository.getRun(paused.runId)?.status).toBe("paused");
  expect(runRepository.getRun(live.runId)?.status).toBe("running");
  expect(sqlite.query("SELECT status FROM tool_calls WHERE id=?").get(callId)).toEqual({ status: "cancelled" });
  const newInThisProcess = history(90, "running");
  const preview = await send("统计2个月前的对话");
  expect(preview.messages.at(-1)?.content).toContain("重启前中断 3 条");
  expect(preview.messages.at(-1)?.content).toContain("1 条待审批");
  expect(preview.pendingApprovalId).toBeUndefined();
  const denied = await send("清理2个月前的对话");
  await runner.resolveApproval(denied.pendingApprovalId!, "denied");
  expect(runRepository.getRun(stale.runId)?.status).toBe("cancelled");
  expect(removed).toEqual([]);
  const state = await send("清理2个月前的对话");
  expect(state.pendingToolCall?.input).toMatchObject({ count: 3 });
  expect(state.pendingToolCall?.input).toHaveProperty("scope", expect.stringContaining("重启前中断 3 条"));
  await runner.resolveApproval(state.pendingApprovalId!, "approved");
  expect(new Set(removed)).toEqual(new Set([stale.threadId, staleEmpty.threadId, unfinished.threadId]));
  expect(state.messages.at(-1)?.content).toContain("1 条待审批");
  for (const { runId } of [live, waiting, paused, recent, newInThisProcess]) {
    expect(runRepository.getRun(runId)).not.toBeNull();
  }
  const repeat = await send("清理2个月前的对话");
  expect(repeat.pendingApprovalId).toBeUndefined();
  expect(repeat.messages.at(-1)?.content).toContain("1 条待审批");
});

test("reviewed threads are rechecked for new turns, pending approvals and title changes", async () => {
  const resumed = history(90, "running");
  const changed = history(90, "running");
  const waiting = history(90, "running");
  const unchanged = history(90, "running");
  runner.recoverInterruptedRuns();
  const state = await send("清理2个月前的对话");
  expect(state.pendingToolCall?.input).toMatchObject({ count: 4 });
  const newTurn = history(90, "completed", resumed.threadId);
  sqlite.run("UPDATE threads SET updated_at=(SELECT started_at FROM runs WHERE id=?) WHERE id=?",
    [resumed.runId, resumed.threadId]);
  threadRepository.renameThread(changed.threadId, "edited");
  const pending = history(90, "waiting_for_approval", waiting.threadId);
  requestApproval(pending);
  await runner.resolveApproval(state.pendingApprovalId!, "approved");
  expect(removed).toEqual([unchanged.threadId]);
  expect(state.messages.at(-1)?.content).toContain("3 条已变化或不存在");
  for (const { runId } of [resumed, newTurn, changed, waiting, pending]) {
    expect(runRepository.getRun(runId)).not.toBeNull();
  }
});
