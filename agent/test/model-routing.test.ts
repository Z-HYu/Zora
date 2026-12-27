import { afterEach, beforeEach, expect, spyOn, test } from "bun:test";
import { AgentRunner } from "../src/agent/runner";
import { EventBus } from "../src/events/bus";
import { parseManagementProposal } from "../src/agent/routing/management-route";
import type { CreateRunInput } from "../src/agent/run/store";
import { sqlite } from "../src/database/db";
import { runRepository, threadRepository } from "../src/database/repository";
import { assertTestDatabase } from "../src/database/testHome";
import type { ZoraEvent } from "../src/events/protocol";
import { modelRouter } from "../src/models/router";
import type { ModelBackend, ModelRequest, ModelStreamEvent } from "../src/models/types";
import { skillRegistry } from "../src/skills/registry";
import { DELETE, PREVIEW, SELF_MANAGEMENT } from "../src/skills/selfManagementIntent";

const text = "麻烦把两个月之前的聊天记录都删掉";
function proposal(range = "两个月之前", scope = "all_before") {
  return { skillId: SELF_MANAGEMENT, action: "delete", range, scope };
}
const replies: ModelStreamEvent[] = [];
const requests: ModelRequest[] = [];
const events: ZoraEvent[] = [];
const threadIds = new Set<string>();
let runner: AgentRunner;
const backend: ModelBackend = {
  id: "scripted",
  name: "route-test",
  type: "openai-compatible",
  async *generateStream(request) {
    requests.push(request);
    const result = replies.shift();
    if (!result) throw new Error("unexpected model request");
    yield result;
  },
};
let restore: () => void;
beforeEach(() => {
  assertTestDatabase(sqlite.filename);
  skillRegistry.scan();
  const spy = spyOn(modelRouter, "getBackend").mockReturnValue(backend);
  restore = () => spy.mockRestore();
  const bus = new EventBus();
  bus.subscribe((e) => {
    events.push(e);
  });
  runner = new AgentRunner({ events: bus });
});
afterEach(() => {
  restore();
  for (const id of threadIds) runner.deleteThread(id);
  threadIds.clear();
  requests.length = replies.length = events.length = 0;
  skillRegistry.toggleSkill(SELF_MANAGEMENT, true);
});
async function send(message: string, options: Partial<CreateRunInput> = {}) {
  const state = runner.createRun({
    input: [{ type: "text", text: message }],
    privacyMode: "allow_cloud",
    ...options,
  });
  threadIds.add(state.threadId);
  await runner.startRun(state.id);
  return state;
}
function seed() {
  const id = crypto.randomUUID();
  const threadId = threadRepository.createThread(crypto.randomUUID(), "PRIVATE_TITLE").id;
  threadIds.add(threadId);
  runRepository.createRun(id, threadId, "d", []);
  runRepository.updateRunStatus(id, "completed");
  sqlite.run("UPDATE threads SET created_at=1,updated_at=1 WHERE id=?", [threadId]);
  return id;
}

test("fixed commands stay local even with a real model selected and zero inference budget", async () => {
  const state = await send("/history preview 2 month", { budgets: { maxModelCalls: 0 } });
  expect(state.status).toBe("completed");
  expect(state.counters.toolCalls).toBe(1);
  expect(requests).toHaveLength(0);
  expect(events.find((e) => e.type === "step.finished")?.payload).toMatchObject({
    source: "explicit",
    execution_mode: "local",
    route_model_calls: 0,
  });
});

test("semantic delete sends only current text, caches its plan through local review and rechecks scope", async () => {
  const old = seed();
  const prior = await send("/status");
  events.length = 0;
  replies.push({ text: JSON.stringify(proposal()), done: true });
  const state = await send(text, { threadId: prior.threadId, budgets: { maxModelCalls: 1 } });
  expect(state.id).not.toBe(prior.id);
  expect(state.status).toBe("waiting_for_approval");
  expect(state.pendingToolCall?.toolName).toBe(DELETE);
  expect(events.find(e => e.type === "approval.requested")?.payload.summary).toContain("不区分标题或内容");
  expect(runRepository.getRun(old)).not.toBeNull();
  expect(requests).toHaveLength(1);
  expect(requests[0]!.messages).toHaveLength(2);
  expect(requests[0]!.messages[1]?.content).toBe(text);
  expect(JSON.stringify(requests)).not.toContain("PRIVATE_TITLE");
  expect(requests[0]!.policy).toMatchObject({ thinking: "off", allowTools: false });
  expect(events.find((e) => e.type === "model.started")?.payload.purpose).toBe("routing");
  expect(events.find((e) => e.type === "step.finished")?.payload).toMatchObject({
    source: "model",
    execution_mode: "hybrid",
    skill_id: SELF_MANAGEMENT,
    route_model_calls: 1,
    tool_names: [PREVIEW, DELETE],
  });
  const late = seed();
  await runner.resolveApproval(state.pendingApprovalId!, "approved");
  expect(requests).toHaveLength(1);
  expect(state.status).toBe("completed");
  expect(runRepository.getRun(old)).toBeNull();
  expect(runRepository.getRun(late)).not.toBeNull();
});

test("incomplete scope, invented parameters, IDs and injected deletes never authorize a tool", () => {
  const now = new Date(2026, 11, 19);
  for (const raw of [
    proposal("1个月前"),
    { skillId: SELF_MANAGEMENT, action: "delete", range: "两个月之前" },
    { ...proposal(), scope: "filtered" },
    { ...proposal(), ids: ["private"] },
    { ...proposal(), cutoff: "2025-01-01" },
    "not-json",
  ]) {
    const result = parseManagementProposal(text, raw, now);
    expect(result?.toolNames ?? []).toEqual([]);
    expect(result?.management).toBeUndefined();
  }
  expect(
    parseManagementProposal("查一下国庆节之前的对话有多少", { skillId: SELF_MANAGEMENT, action: "preview", range: "国庆节之前" }, now)
      ?.management,
  )
    .toEqual({ action: "preview", before: new Date(2026, 9, 1).getTime() });
});

test("route privacy, skill controls, invalid output and tool injection fail closed", async () => {
  for (const options of [{ privacyMode: "local_only" }, { budgets: { maxModelCalls: 0 } }] as const) {
    const state = await send(text, options);
    expect(state.status).toBe("failed");
    expect(state.counters.toolCalls).toBe(0);
    expect(state.counters.modelCalls).toBe(0);
  }
  for (const options of [
    { remote: true }, { browser: true }, { skillSelection: { mode: "off" } },
    { skillSelection: { mode: "explicit", id: "file-organizer" } },
    { input: [{ type: "text", text }, { type: "file", name: "untrusted.txt" }] },
  ] satisfies Partial<CreateRunInput>[]) {
    replies.push({ text: JSON.stringify(proposal()), done: true });
    const state = await send(text, options);
    expect(state.counters.modelCalls).toBe(1);
    expect(state.counters.toolCalls).toBe(0);
    expect(state.pendingApprovalId).toBeUndefined();
  }
  skillRegistry.toggleSkill(SELF_MANAGEMENT, false);
  replies.push({ text: JSON.stringify(proposal()), done: true });
  expect((await send(text)).counters.toolCalls).toBe(0);
  skillRegistry.toggleSkill(SELF_MANAGEMENT, true);
  for (
    const response of [{ text: "{}", done: true }, { text: JSON.stringify(proposal()), done: false }, { done: true, error: "failed" }, {
      done: true,
      toolCall: { name: DELETE, arguments: {} },
    }]
  ) {
    replies.push(response);
    const state = await send(text);
    expect(state.counters.modelCalls).toBe(1);
    expect(state.counters.toolCalls).toBe(0);
    expect(state.pendingApprovalId).toBeUndefined();
    expect(state.status).toBe("completed");
    expect(events.filter((e) => e.type === "step.finished").at(-1)?.payload.classifier).toBe("failed");
  }
});

test("a nonliteral semantic match chooses an enabled skill while the local manifest bounds the model", async () => {
  replies.push({
    text: JSON.stringify({ intent: "execution", complexity: "complex", skillId: "file-organizer" }),
    done: true,
  }, { text: "已分组", done: true });
  const state = await send(
    "这些资料请帮忙分门别类，交付时只给出每一组的文件清单，内容包括项目计划、收据和随手拍摄的照片",
  );
  expect(state.status).toBe("completed");
  expect(events.find((e) => e.type === "skill.activated")?.payload.skill_id).toBe("file-organizer");
  expect(requests[1]?.policy?.allowTools).toBe(false);
  expect(state.counters.toolCalls).toBe(0);
});

test("an ambiguous request cannot expand its permissions through malformed output or an unavailable skill", async () => {
  for (
    const raw of [
      "not-json",
      '{"intent":"execution","complexity":"simple","toolNames":["shell.run"]}',
      '{"intent":"execution","complexity":"simple","skillId":"zora-self-management"}',
      '{"intent":"execution","complexity":"complex","skillId":"not-installed"}',
    ]
  ) {
    replies.push({ text: raw, done: true });
    const state = await send("删除那些过期的东西");
    expect(state.status).toBe("completed");
    expect(state.counters.modelCalls).toBe(1);
    expect(state.counters.toolCalls).toBe(0);
    expect(state.pendingApprovalId).toBeUndefined();
  }
});

test("relative and calendar ranges are grounded locally and invalid dates cannot widen scope", () => {
  const now = new Date(2026, 11, 19);
  const parse = (range: string) =>
    parseManagementProposal("请把" + range + "的对话都清理掉", proposal(range), now)?.management;
  expect(parse("超过半年未更新")).toEqual({ action: "delete", amount: 6, unit: "月" });
  expect(parse("上个月之前")).toEqual({ action: "delete", before: new Date(2026, 10, 1).getTime() });
  expect(parse("去年12月1日之前")).toEqual({ action: "delete", before: new Date(2025, 11, 1).getTime() });
  for (const range of ["今年2月30日之前", "2027年1月1日之前", "0天前", "最近一个月", "去年"]) {
    expect(parse(range)).toBeUndefined();
  }
});

test("greetings, short requests, former fixed phrases and skill triggers all reach the same classifier", async () => {
  const examples = [
    "你好，帮我把桌面上的文件按照类型分类。",
    "统计2个月前的对话",
    "如何删除文件？",
    "整理文件",
    "画一只猫",
    "运行命令 ls",
    "hello",
  ];
  for (const message of examples) {
    replies.push({ text: '{"intent":"planning","complexity":"complex"}', done: true },
      { text: "This turn is a plan.", done: true });
    const state = await send(message);
    expect(state.status).toBe("completed");
    expect(state.counters.modelCalls).toBe(2);
    expect(state.counters.toolCalls).toBe(0);
    expect(requests.at(-2)?.messages[1]?.content).toBe(message);
    expect(requests.at(-2)?.messages[0]?.content).toContain(SELF_MANAGEMENT);
    expect(requests.at(-1)?.policy).toMatchObject({ intent: "planning", allowTools: false });
  }
  expect(events.some(e => e.type === "skill.activated")).toBe(false);
});

test("only the model decides whether a history message is actionable or needs clarification", async () => {
  for (const message of [
    "不要把两个月之前的对话删掉", "请把两个月之前关于财务的聊天记录都删掉",
  ]) {
    replies.push({ text: JSON.stringify({ skillId: SELF_MANAGEMENT, action: "clarify" }), done: true });
    const state = await send(message);
    expect(state.counters.modelCalls).toBe(1);
    expect(state.counters.toolCalls).toBe(0);
    expect(state.pendingApprovalId).toBeUndefined();
  }
  const old = seed();
  replies.push({
    text: JSON.stringify({ skillId: SELF_MANAGEMENT, action: "preview", range: "两个月之前" }), done: true,
  });
  const preview = await send("查一下两个月之前的对话有多少");
  expect(preview.counters.toolCalls).toBe(1);
  expect(preview.pendingApprovalId).toBeUndefined();
  expect(preview.messages.at(-1)?.content).toContain("仅预览");
  for (const [message, range, scope] of [
    ["帮我删除两个月之前的所有聊天，不用再解释了。", "两个月之前"],
    ["两个月以前的聊天我都不想留了。", "两个月以前"],
    ["历史记录只保留最近两个月的。", "最近两个月", "retain_recent"],
    ["Get rid of conversations older than two months.", "older than two months"],
  ] as const) {
    replies.push({ text: JSON.stringify(proposal(range, scope)), done: true });
    const state = await send(message);
    expect(state.status).toBe("waiting_for_approval");
    expect(state.counters.modelCalls).toBe(1);
    expect(state.pendingToolCall?.toolName).toBe(DELETE);
    await runner.resolveApproval(state.pendingApprovalId!, "denied");
    expect(runRepository.getRun(old)).not.toBeNull();
  }
});

test("a greeting can lead to a narrow execution plan, with no keyword-based skill replacement", async () => {
  replies.push(
    { text: JSON.stringify({ intent: "execution", complexity: "complex", tool: "file.read" }), done: true },
    { text: "请提供文件路径。", done: true },
  );
  const state = await send("你好，帮我读取一下桌面上的文件。");
  expect(state.status).toBe("completed");
  expect(requests).toHaveLength(2);
  expect(requests[1]?.policy).toMatchObject({ intent: "execution", toolNames: ["file.read"] });
  expect(events.some(e => e.type === "skill.activated")).toBe(false);
});

test("a model cannot shorten the quoted time range by dropping digits, units or a calendar year", () => {
  const now = new Date(2026, 11, 19);
  for (const [input, range] of [
    ["删除12个月前的对话", "2个月前"],
    ["删除十二个月前的对话", "二个月前"],
    ["删除去年12月1日之前的对话", "12月1日之前"],
    ["删除两个月前和三个月前的对话", "两个月前"],
    ["删除上个月之前和国庆之前的对话", "国庆之前"],
  ] as const) {
    expect(parseManagementProposal(input, proposal(range), now)?.management).toBeUndefined();
  }
});
