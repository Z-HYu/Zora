import { afterEach, beforeEach, expect, spyOn, test } from "bun:test";
import { AgentRunner } from "../src/agent/runner";
import { EventBus } from "../src/events/bus";
import { parseManagementProposal } from "../src/agent/routing/hybrid-router";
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
function proposal(action = "delete", range = "两个月之前") {
  return JSON.stringify({ skillId: SELF_MANAGEMENT, action, range });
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
  const state = await send("统计2个月前的对话", { budgets: { maxModelCalls: 0 } });
  expect(state.status).toBe("completed");
  expect(state.counters.toolCalls).toBe(1);
  expect(requests).toHaveLength(0);
  expect(events.find((e) => e.type === "step.finished")?.payload).toMatchObject({
    source: "heuristic",
    execution_mode: "local",
    route_model_calls: 0,
  });
});

test("semantic delete sends only current text, caches its plan through local review and rechecks scope", async () => {
  const old = seed();
  const prior = await send("查看 Zora 状态");
  events.length = 0;
  replies.push({ text: proposal(), done: true });
  const state = await send(text, { threadId: prior.threadId, budgets: { maxModelCalls: 1 } });
  expect(state.id).not.toBe(prior.id);
  expect(state.status).toBe("waiting_for_approval");
  expect(state.pendingToolCall?.toolName).toBe(DELETE);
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

test("unsupported filters, negation, invented parameters, IDs and injected deletes never authorize a tool", () => {
  const now = new Date(2026, 11, 19);
  for (
    const [message, raw] of [
      ["帮我把国庆节之前没用的聊天整理一下", proposal("delete", "国庆节之前")],
      ["不要把两个月之前的对话删掉", proposal()],
      ["查一下两个月之前的对话有多少", proposal()],
      ["请把两个月之前关于财务的聊天记录都删掉", proposal()],
      [text, proposal("delete", "1个月前")],
      [text, JSON.stringify({ ...JSON.parse(proposal()), ids: ["private"] })],
      [text, '{"action":"delete","cutoff":"2025-01-01"}'],
      [text, "not-json"],
    ] as const
  ) {
    const result = parseManagementProposal(message, raw, now);
    expect(result?.toolNames ?? []).toEqual([]);
    expect(result?.management).toBeUndefined();
  }
  expect(
    parseManagementProposal("查一下国庆节之前的对话有多少", proposal("preview", "国庆节之前"), now)
      ?.management,
  )
    .toEqual({ action: "preview", before: new Date(2026, 9, 1).getTime() });
});

test("route privacy, skill controls, invalid output and tool injection fail closed", async () => {
  for (
    const options of [{ remote: true }, { browser: true }, { privacyMode: "local_only" }, {
      skillSelection: { mode: "off" },
    }, { budgets: { maxModelCalls: 0 } }] as const
  ) {
    const state = await send(text, options);
    expect(state.counters.toolCalls).toBe(0);
    expect(state.counters.modelCalls).toBe(0);
  }
  skillRegistry.toggleSkill(SELF_MANAGEMENT, false);
  expect((await send(text)).counters.modelCalls).toBe(0);
  skillRegistry.toggleSkill(SELF_MANAGEMENT, true);
  for (
    const response of [{ text: "{}", done: true }, { done: true, error: "failed" }, {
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
    parseManagementProposal("请把" + range + "的对话都清理掉", proposal("delete", range), now)?.management;
  expect(parse("超过半年未更新")).toEqual({ action: "delete", amount: 6, unit: "月" });
  expect(parse("上个月之前")).toEqual({ action: "delete", before: new Date(2026, 10, 1).getTime() });
  expect(parse("去年12月1日之前")).toEqual({ action: "delete", before: new Date(2025, 11, 1).getTime() });
  for (const range of ["今年2月30日之前", "2027年1月1日之前", "0天前", "最近一个月", "去年"]) {
    expect(parse(range)).toBeUndefined();
  }
});
