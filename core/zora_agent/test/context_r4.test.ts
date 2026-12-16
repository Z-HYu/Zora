import { expect, test } from "bun:test";
import { reduceTask } from "../src/agent/activeTask";
import { compactMessages, estimateMessagesTokens } from "../src/agent/compactor";
import { contextBuilder, ContextBudgetExceededError } from "../src/agent/context";
import type { AgentMessage } from "../src/agent/state";
import { RunStore } from "../src/agent/store";
import { messageRepository, runSummaryRepository } from "../src/database/repository";

function msg(content: string, role: AgentMessage["role"] = "user"): AgentMessage {
  return { id: crypto.randomUUID(), role, content, createdAt: Date.now() };
}
const options = { contextWindow: 1536, enableMemoryRecall: false };
const longAnswer = () => msg("细节".repeat(5000), "assistant");

test("R4 report, summary and recheck steps carry the subject and restrictions across checkpoints", () => {
  const state = new RunStore().create({ input: [] });
  state.messages = [msg("分析订单流水"), msg("按地区分组"), msg("不要提交结果"), longAnswer(), msg("继续")];
  state.compactionSummary = contextBuilder.build(state, undefined, options).budget.compaction.summary;
  for (const step of ["请生成报告", "请总结分析结果", "再检查一遍", "改成 Markdown 表格"]) {
    state.messages.push(msg(step), longAnswer(), msg("好的"));
    const ctx = contextBuilder.build(state, undefined, options);
    state.compactionSummary = JSON.parse(JSON.stringify(ctx.budget.compaction.summary));
    const task = reduceTask([], state.compactionSummary).task;
    expect(task.request).toBe("分析订单流水");
    expect(task.constraints).toContain("不要提交结果");
    const prompt = ctx.messages.map(m => m.content).join("\n");
    for (const part of ["分析订单流水", "按地区分组", "不要提交结果", step]) {
      expect(prompt).toContain(part);
    }
  }
  for (const format of ["改成英文输出", "改为按时间排序", "换成中文回答", "改为只给结论"]) {
    const next = reduceTask([msg(format)], state.compactionSummary).task;
    expect(next.request).toBe("分析订单流水");
    expect(next.constraints).toContain("不要提交结果");
    expect([...next.supplements, ...next.constraints]).toContain(format);
  }
  for (const change of ["换个任务，分析销售趋势", "改为分析销售趋势", "改为分析销售趋势并用表格输出"]) {
    const next = reduceTask([msg(change)], state.compactionSummary).task;
    expect(next.request).toBe(change);
    expect(next.supplements).toEqual([]);
    expect(next.constraints).toEqual([]);
  }
});

test("R4 a short prohibition between large attachments survives the final context fit", () => {
  const state = new RunStore().create({ input: [] });
  state.messages = [
    msg("审核月报"), msg("必须参考以下材料" + "甲".repeat(1200)), msg("不要发送给客户"),
    msg("必须保留以下附录" + "乙".repeat(1200)), longAnswer(), msg("继续")
  ];
  for (const cold of [false, true]) {
    const ctx = contextBuilder.build(state, undefined, { ...options, contextWindow: 2048 });
    const prompt = ctx.messages.map(m => m.content).join("\n");
    for (const part of ["审核月报", "必须参考以下材料", "不要发送给客户", "必须保留以下附录"]) {
      expect(prompt).toContain(part);
    }
    expect(estimateMessagesTokens(ctx.messages)).toBeLessThanOrEqual(1536);
    if (!cold) {
      state.compactionSummary = JSON.parse(JSON.stringify(ctx.budget.compaction.summary));
      state.messages = state.messages.slice(-1);
    }
  }
});

test("R4 single long user turn retains embedded restrictions in tool and simple mode", () => {
  const state = new RunStore().create({ input: [] });
  const original = "分析这份资料。" + "甲".repeat(1300) + "。不要修改原文件。" + "乙".repeat(1300) + "。请给建议。";
  state.messages = [msg(original)];
  for (const build of ["build", "buildSimple"] as const) {
    const ctx = contextBuilder[build](state, undefined, options);
    const prompt = ctx.messages.map(m => m.content).join("\n");
    expect(prompt).toContain("分析这份资料");
    expect(prompt).toContain("不要修改原文件");
    expect(prompt).toContain("请给建议");
    expect(estimateMessagesTokens(ctx.messages)).toBeLessThanOrEqual(1024);
    expect(state.messages[0]!.content).toBe(original);
  }
});

test("R4 checkpoint size is bounded and does not duplicate long constraints or their source text", () => {
  const rules = Array.from({ length: 28 }, (_, i) => msg("必须保留" + i + "号附录" + "甲".repeat(1000)));
  const messages = [msg("检查附录"), ...rules, msg(rules[0]!.content), longAnswer(), msg("继续")];
  const { summary } = compactMessages(messages, { messageBudgetTokens: 1000 });
  const json = JSON.stringify(summary);
  expect(json.length).toBeLessThan(6000);
  expect(json.split("必须保留0号附录")).toHaveLength(2);
  expect(reduceTask([], summary).task.sourceMessageIds).toContain(rules[0]!.id);
  expect(json).not.toContain("甲".repeat(500));
});

test("R4 overflow rules replay from SQLite after restart and fail closed when the window is too small", () => {
  const state = new RunStore().create({ input: [] });
  const rules = Array.from({ length: 125 }, (_, i) => "禁止向第" + i + "组客户发送报告");
  state.messages = [msg("审阅订单"), ...rules.map(rule => msg(rule)), longAnswer(), msg("继续")];
  const result = compactMessages(state.messages, { messageBudgetTokens: 2048 });
  const summary = result.summary!;
  expect(reduceTask([], summary).task.constraints.length).toBeLessThan(rules.length);
  for (const m of state.messages) messageRepository.addMessage(m.id, state.id, m.role, { text: m.content });
  runSummaryRepository.saveSummary({
    id: crypto.randomUUID(), runId: state.id, summary,
    compactedUpToMessageId: summary.compactedUpToMessageId, messageCount: summary.messageCount,
    beforeTokens: result.beforeTokens, afterTokens: result.afterTokens
  });
  const resumed = new RunStore().hydrateFromDb(state.id)!;
  for (const run of [state, resumed]) {
    expect(() => contextBuilder.build(run, undefined, options)).toThrow(ContextBudgetExceededError);
    const ctx = contextBuilder.build(run, undefined, { ...options, contextWindow: 8192 });
    const prompt = ctx.messages.map(m => m.content).join("\n");
    for (const rule of rules) expect(prompt).toContain(rule);
  }
});

test("R4 tight windows keep an actual task subject alongside all required rules", () => {
  const state = new RunStore().create({ input: [] });
  const rules = Array.from({ length: 87 }, (_, i) => "禁止向第" + i + "组客户发送原报告");
  state.messages = [
    msg("审核月报"), msg("请以表格输出"), msg("按地区分组"), msg("其他上下文" + "甲".repeat(500)),
    ...rules.map(rule => msg(rule)), msg("继续")
  ];
  const ctx = contextBuilder.build(state, undefined, options);
  const prompt = ctx.messages.map(m => m.content).join("\n");
  expect(prompt).toContain("Current goal: 审核月报");
  for (const rule of rules) expect(prompt).toContain(rule);
  expect(estimateMessagesTokens(ctx.messages)).toBeLessThanOrEqual(1024);
});

test("R4 previously stored long materials and mixed instructions keep their effective rules", () => {
  const state = new RunStore().create({ input: [] });
  state.compactionSummary = {
    goal: "审核月报", decisions: [], filesTouched: [], openIssues: [], messageCount: 3, updatedAt: 1,
    constraints: ["必须参考以下材料" + "甲".repeat(1200), "不要发送给客户", "必须保留以下附录" + "乙".repeat(1200)]
  };
  state.messages = [msg("必须用中文。按地区分组。" + "分析数据".repeat(500)), longAnswer(), msg("请生成报告")];
  const ctx = contextBuilder.build(state, undefined, options);
  const prompt = ctx.messages.map(m => m.content).join("\n");
  for (const part of ["审核月报", "必须用中文", "按地区分组", "不要发送给客户", "请生成报告"]) {
    expect(prompt).toContain(part);
  }
  expect(estimateMessagesTokens(ctx.messages)).toBeLessThanOrEqual(1024);
});

test("R4 missing sources for overflow rules stop the run before model or tool dispatch", async () => {
  const { AgentRunner } = await import("../src/agent/runner");
  const { EventBus } = await import("../src/agent/events");
  const events = new EventBus();
  const runner = new AgentRunner({ events });
  const state = runner.createRun({ input: [{ type: "text", text: "继续" }] });
  state.compactionSummary = {
    goal: "审核月报", decisions: [], filesTouched: [], openIssues: [], messageCount: 40, updatedAt: 1,
    constraints: ["不要发送给客户"], constraintsOverflow: true, compactedUpToMessageId: "missing"
  };
  await runner.startRun(state.id);
  expect(state.status).toBe("failed");
  expect(state.error).toContain("restore active constraints");
  expect(state.counters.modelCalls).toBe(0);
  expect(state.counters.toolCalls).toBe(0);
});

test("R4 ordinary words containing 别 do not pin an entire document as a prohibition", () => {
  const state = new RunStore().create({ input: [] });
  state.messages = [msg("请分别识别以下内容的类别：" + "甲".repeat(3000) + "。请别上传文件。")];
  const ctx = contextBuilder.build(state, undefined, options);
  const prompt = ctx.messages.map(m => m.content).join("\n");
  expect(prompt).toContain("请分别识别以下内容的类别");
  expect(reduceTask(state.messages).task.constraints).toEqual(["请别上传文件"]);
  expect(prompt).toContain("请别上传文件");
  expect(estimateMessagesTokens(ctx.messages)).toBeLessThanOrEqual(1024);
});
