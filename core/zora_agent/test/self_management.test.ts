import { afterEach, beforeEach, expect, test } from "bun:test";
import { AgentRunner } from "../src/agent/runner";
import { EventBus } from "../src/agent/events";
import { runStore } from "../src/agent/store";
import { classifyTaskHeuristic } from "../src/agent/task_router";
import { captureInterruptedHistory } from "../src/tools/historyScope";
import { sqlite } from "../src/database/db";
import { assertTestDatabase } from "../src/database/testHome";
import { approvalRepository, messageRepository, runRepository } from "../src/database/repository";
import { skillRegistry } from "../src/skills/registry";
import {
  cutoffFor,
  DELETE,
  managementRequest,
  PREVIEW,
  SELF_MANAGEMENT,
} from "../src/skills/selfManagementIntent";
import { skillMatcher } from "../src/skills/matcher";
import type { ZoraEvent } from "../src/events/protocol";
import { toolRegistry } from "../src/tools/registry";
import { capabilityResolver } from "../src/agent/prompt/capabilityResolver";
import { getSecurityPolicy, setSecurityPolicy } from "../src/security/policy";

const created = new Set<string>();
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
  captureInterruptedHistory(0);
  runner = new AgentRunner({ events: bus, onHistoryRemoved: (ids) => removed.push(...ids) });
});
afterEach(() => {
  for (const id of created) runner.deleteRun(id);
  created.clear();
  skillRegistry.toggleSkill(SELF_MANAGEMENT, true);
});

function history(days: number, status = "completed") {
  const id = "self_" + crypto.randomUUID();
  created.add(id);
  runRepository.createRun(id, "device_local", "secret title", []);
  messageRepository.addMessage("msg_" + id, id, "user", { text: "secret text" });
  const when = Date.now() - days * 86400000;
  sqlite.run("UPDATE runs SET created_at=?,updated_at=?,status=? WHERE id=?", [when, when, status, id]);
  return id;
}
function interruptedHistory() {
  const id = history(90, "running");
  sqlite.run("UPDATE messages SET created_at=(SELECT updated_at FROM runs WHERE id=?) WHERE run_id=?", [id, id]);
  return id;
}

async function send(text = examples, options: { remote?: boolean; off?: boolean; runId?: string } = {}) {
  const state = runner.createRun({
    input: [{ type: "text", text }],
    modelId: "mock-backend",
    remote: options.remote,
    skillSelection: options.off ? { mode: "off" } : undefined,
    runId: options.runId,
  });
  created.add(state.id);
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
  const old = history(70);
  const changed = history(60);
  const active = history(65, "running");
  const paused = history(65, "paused");
  const pending = history(65);
  approvalRepository.addApproval("a_" + pending, pending, "t_" + pending, "pending", {});
  const recent = history(1);
  const current = history(90);
  runStore.hydrateFromDb(old);
  const state = await send(examples, { runId: current });
  expect(state.status).toBe("waiting_for_approval");
  expect(state.counters.modelCalls).toBe(0);
  expect(state.pendingToolCall?.toolName).toBe(DELETE);
  expect(state.pendingToolCall?.input).toMatchObject({ count: 2 });
  const approval = seen.find((e) => e.type === "approval.requested")!;
  expect(approval.payload.summary).toContain("永久删除 2 条");
  expect(approval.payload.summary).toContain("无法撤销");
  expect(JSON.stringify(seen)).not.toContain("secret");
  expect(runRepository.getRun(old)).not.toBeNull();
  runRepository.updateRunStatus(changed, "completed");
  const late = history(65);
  const approvalId = state.pendingApprovalId!;
  await runner.resolveApproval(approvalId, "approved");
  expect(state.status).toBe("completed");
  expect(state.messages.at(-1)?.content).toContain("已永久删除 1 条");
  expect(state.messages.at(-1)?.content).toContain("跳过");
  expect(runRepository.getRun(old)).toBeNull();
  expect(runStore.get(old)).toBeUndefined();
  expect(removed).toEqual([old]);
  expect(messageRepository.getMessagesForRun(old)).toHaveLength(0);
  for (const id of [changed, active, paused, pending, recent, current, late]) {
    expect(runRepository.getRun(id)).not.toBeNull();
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
  expect(runRepository.getRun(old)).not.toBeNull();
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
    `CREATE TEMP TRIGGER prevent_history_drop BEFORE DELETE ON runs WHEN OLD.id='${second}' BEGIN SELECT RAISE(ABORT,'fail'); END`,
  );
  try {
    await runner.resolveApproval(state.pendingApprovalId!, "approved");
  } finally {
    sqlite.run("DROP TRIGGER prevent_history_drop");
  }
  expect(state.status).toBe("failed");
  expect(runRepository.getRun(first)).not.toBeNull();
  expect(messageRepository.getMessagesForRun(first)).toHaveLength(1);
  expect(runRepository.getRun(second)).not.toBeNull();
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
    expect(runRepository.getRun(old)).not.toBeNull();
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
  expect(runRepository.getRun(old)).not.toBeNull();
  expect(removed).toEqual([]);
});

test("restart leftovers are shown separately and require a fresh review, pending and live work survive", async () => {
  const stale = interruptedHistory();
  const staleEmpty = interruptedHistory();
  sqlite.run("DELETE FROM messages WHERE run_id=?", [staleEmpty]);
  const waiting = history(90, "waiting_for_approval");
  approvalRepository.addApproval("a_" + waiting, waiting, "tc_" + waiting, "review", {});
  const live = interruptedHistory();
  runStore.hydrateFromDb(live);
  const recentMessage = history(90, "running");
  const paused = history(90, "paused");
  const unfinished = interruptedHistory();
  sqlite.run(`INSERT INTO tool_calls(id,run_id,tool_name,input_json,risk,status,created_at)
    SELECT ?,id,'file.read','{}','low','requested',updated_at FROM runs WHERE id=?`, ["tc_" + unfinished, unfinished]);
  captureInterruptedHistory(Date.now());
  const newInThisProcess = interruptedHistory();
  const preview = await send("统计2个月前的对话");
  expect(preview.messages.at(-1)?.content).toContain("重启前中断 2 条");
  expect(preview.messages.at(-1)?.content).toContain("1 条待审批");
  expect(preview.pendingApprovalId).toBeUndefined();
  const denied = await send("清理2个月前的对话");
  await runner.resolveApproval(denied.pendingApprovalId!, "denied");
  expect(runRepository.getRun(stale)?.status).toBe("running");
  expect(removed).toEqual([]);
  const state = await send("清理2个月前的对话");
  expect(state.pendingToolCall?.input).toMatchObject({ count: 2 });
  expect(state.pendingToolCall?.input).toHaveProperty("scope", expect.stringContaining("重启前中断 2 条"));
  await runner.resolveApproval(state.pendingApprovalId!, "approved");
  expect(new Set(removed)).toEqual(new Set([stale, staleEmpty]));
  expect(state.messages.at(-1)?.content).toContain("1 条待审批");
  for (const id of [live, waiting, paused, recentMessage, unfinished, newInThisProcess]) {
    expect(runRepository.getRun(id)).not.toBeNull();
  }
  const repeat = await send("清理2个月前的对话");
  expect(repeat.pendingApprovalId).toBeUndefined();
  expect(repeat.messages.at(-1)?.content).toContain("1 条待审批");
});

test("interrupted history is rechecked for activity, approvals and resumed runs before deleting", async () => {
  const resumed = interruptedHistory();
  const changed = interruptedHistory();
  const waiting = interruptedHistory();
  const unchanged = interruptedHistory();
  captureInterruptedHistory(Date.now());
  const state = await send("清理2个月前的对话");
  expect(state.pendingToolCall?.input).toMatchObject({ count: 4 });
  runStore.hydrateFromDb(resumed);
  messageRepository.addMessage("new_" + changed, changed, "user", { text: "new message" });
  approvalRepository.addApproval("a_" + waiting, waiting, "tc_" + waiting, "review", {});
  await runner.resolveApproval(state.pendingApprovalId!, "approved");
  expect(removed).toEqual([unchanged]);
  expect(state.messages.at(-1)?.content).toContain("3 条已变化或不存在");
  for (const id of [resumed, changed, waiting]) expect(runRepository.getRun(id)).not.toBeNull();
});
