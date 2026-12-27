import { withLocale } from "../src/i18n/locale";
import { afterEach, beforeEach, expect, test } from "bun:test";
import { AgentRunner } from "../src/agent/runner";
import { EventBus } from "../src/events/bus";
import { runStore } from "../src/agent/run/store";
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
  parseManagementCommand,
  PREVIEW,
  SELF_MANAGEMENT,
} from "../src/skills/selfManagementIntent";
import { createZoraEvent, type ZoraEvent } from "../src/events/protocol";
import { toolRegistry } from "../src/tools/registry";
import { capabilityResolver } from "../src/agent/context/prompt/capability-resolver";
import { getSecurityPolicy, setSecurityPolicy } from "../src/security/policy";

const threadIds = new Set<string>();
const cleanupCommand = "/history delete 1 month";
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

async function send(
  text = cleanupCommand,
  options: { remote?: boolean; browser?: boolean; off?: boolean; threadId?: string } = {},
) {
  const state = runner.createRun({
    input: [{ type: "text", text }],
    modelId: "mock-backend",
    remote: options.remote,
    browser: options.browser,
    skillSelection: options.off ? { mode: "off" } : undefined,
    threadId: options.threadId,
  });
  threadIds.add(state.threadId);
  await runner.startRun(state.id);
  return state;
}

test("local commands validate the entire range and clamp calendar month boundaries", () => {
  expect(parseManagementCommand(cleanupCommand)).toEqual({ action: "delete", amount: 1, unit: "月" });
  expect(parseManagementCommand("/history preview 30 day")).toEqual({ action: "preview", amount: 30, unit: "天" });
  expect(parseManagementCommand("/history preview 2 week")).toEqual({ action: "preview", amount: 2, unit: "周" });
  expect(parseManagementCommand("/history delete 1 year")).toEqual({ action: "delete", amount: 1, unit: "年" });
  expect(parseManagementCommand("/status")).toEqual({ action: "status" });
  expect(parseManagementCommand("/history help")).toEqual({ action: "help" });
  for (const args of ["1 2 month", "0 day", "3651 day", "1.5 day", "1 hour", "1 month except starred"]) {
    expect(parseManagementCommand(`/history delete ${args}`)).toEqual({ action: "clarify" });
  }
  expect(cutoffFor(new Date(2024, 2, 31, 12), 1, "月")).toEqual(new Date(2024, 1, 29, 12));
  expect(cutoffFor(new Date(2024, 1, 29), 1, "年")).toEqual(new Date(2023, 1, 28));
});

test("mock conversations never infer management commands from natural language or quoted examples", async () => {
  const old = history(90);
  for (const text of [
    "清理1个月前的历史对话",
    "统计一个月前的对话",
    "查看 Zora 状态",
    "你能清理1个月前的历史对话吗？",
    "不要清理1个月前的历史对话",
    "如何删除30天前的聊天记录",
    "清理1个月前的历史对话并删除文件",
    "解释 /history delete 1 month",
  ]) {
    expect(parseManagementCommand(text)).toBeUndefined();
    const state = await send(text);
    expect(state.status).toBe("completed");
    expect(state.counters.toolCalls).toBe(0);
    expect(state.pendingApprovalId).toBeUndefined();
  }
  expect(seen.some((event) => event.type === "skill.activated")).toBe(false);
  expect(runRepository.getRun(old.runId)).not.toBeNull();
});

test("explicit history help explains local approval without a tool or model", async () => {
  const state = await send("/history help");
  expect(state.counters.toolCalls).toBe(0);
  expect(state.counters.modelCalls).toBe(0);
  expect(state.messages.at(-1)?.content).toContain("本机桌面确认");
});

test("a cleanup command cannot discard conditions supplied in another input part", async () => {
  const old = history(90);
  for (const extra of [
    { type: "text", text: "只删项目 A" },
    { type: "file", name: "exceptions.txt" },
  ] as const) {
    const state = runner.createRun({
      input: [{ type: "text", text: cleanupCommand }, extra],
      modelId: "mock-backend",
    });
    threadIds.add(state.threadId);
    await runner.startRun(state.id);
    expect(state.counters.toolCalls).toBe(0);
    expect(state.pendingApprovalId).toBeUndefined();
  }
  expect(runRepository.getRun(old.runId)).not.toBeNull();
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
  const state = await send(cleanupCommand, { threadId: current.threadId });
  expect(state.id).not.toBe(current.runId);
  expect(state.runSeq).toBe(2);
  expect(state.status).toBe("waiting_for_approval");
  expect(state.counters.modelCalls).toBe(0);
  expect(seen.find((event) => event.type === "step.finished" && event.payload.step_name === "task_route")?.payload)
    .toMatchObject({ intent: "execution", tool_names: [PREVIEW, DELETE], route_model_calls: 0 });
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

test("English cleanup previews, approval and denial stay in the originating language", async () => {
  const old = history(90);
  const state = await withLocale("en", () => send());
  expect(state.status).toBe("waiting_for_approval");
  const request = seen.find(event => event.type === "approval.requested")!;
  expect(request.payload.summary).toContain("Permanently delete 1 conversation last updated before");
  expect(request.payload.summary).toContain("cannot be undone");
  expect(request.payload.summary).not.toMatch(/\p{Script=Han}/u);
  expect(state.messages.find(message => message.role === "tool")?.content).toContain("Preview only");
  await withLocale("zh", () => runner.resolveApproval(state.pendingApprovalId!, "denied"));
  expect(state.messages.at(-1)?.content).toContain("No conversations were deleted");
  expect(runRepository.getRun(old.runId)).not.toBeNull();
});

test("denial, disabled skill, remote control, vague scope and read-only prompts cannot remove history", async () => {
  const old = history(62);
  const state = await send();
  await runner.resolveApproval(state.pendingApprovalId!, "denied");
  expect(state.messages.at(-1)?.content).toContain("取消");
  expect(state.status).toBe("completed");
  for (const [request, calls] of [
    ["/history preview 1 month", 1],
    ["/history delete", 0],
    ["/history delete 0 day", 0],
    ["/status", 1],
  ] as const) {
    const result = await send(request);
    expect(result.status).toBe("completed");
    expect(result.counters.modelCalls).toBe(0);
    expect(result.counters.toolCalls).toBe(calls);
    expect(result.pendingApprovalId).toBeUndefined();
  }
  expect((await send(cleanupCommand, { remote: true })).counters.toolCalls).toBe(0);
  expect((await send(cleanupCommand, { browser: true })).counters.toolCalls).toBe(0);
  expect((await send(cleanupCommand, { off: true })).counters.toolCalls).toBe(0);
  skillRegistry.toggleSkill(SELF_MANAGEMENT, false);
  expect((await send()).counters.toolCalls).toBe(0);
  expect(runRepository.getRun(old.runId)).not.toBeNull();
  expect(seen.filter((e) => e.type === "approval.requested")).toHaveLength(1);
});

test("no candidates requires no approval, ordinary calls cannot forge an authorized plan", async () => {
  const state = await send("/history delete 100 year");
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
  const preview = await send("/history preview 2 month");
  expect(preview.messages.at(-1)?.content).toContain("重启前中断 3 条");
  expect(preview.messages.at(-1)?.content).toContain("1 条待审批");
  expect(preview.pendingApprovalId).toBeUndefined();
  const denied = await send("/history delete 2 month");
  await runner.resolveApproval(denied.pendingApprovalId!, "denied");
  expect(runRepository.getRun(stale.runId)?.status).toBe("cancelled");
  expect(removed).toEqual([]);
  const state = await send("/history delete 2 month");
  expect(state.pendingToolCall?.input).toMatchObject({ count: 3 });
  expect(state.pendingToolCall?.input).toHaveProperty("scope", expect.stringContaining("重启前中断 3 条"));
  await runner.resolveApproval(state.pendingApprovalId!, "approved");
  expect(new Set(removed)).toEqual(new Set([stale.threadId, staleEmpty.threadId, unfinished.threadId]));
  expect(state.messages.at(-1)?.content).toContain("1 条待审批");
  for (const { runId } of [live, waiting, paused, recent, newInThisProcess]) {
    expect(runRepository.getRun(runId)).not.toBeNull();
  }
  const repeat = await send("/history delete 2 month");
  expect(repeat.pendingApprovalId).toBeUndefined();
  expect(repeat.messages.at(-1)?.content).toContain("1 条待审批");
});

test("reviewed threads are rechecked for new turns, pending approvals and title changes", async () => {
  const resumed = history(90, "running");
  const changed = history(90, "running");
  const waiting = history(90, "running");
  const unchanged = history(90, "running");
  runner.recoverInterruptedRuns();
  const state = await send("/history delete 2 month");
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
