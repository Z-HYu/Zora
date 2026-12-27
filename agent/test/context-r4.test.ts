import { expect, test } from "bun:test";
import {
  compactMessages,
  estimateMessagesTokens,
  normalizeCompactionSummary
} from "../src/agent/context/compactor";
import { contextBuilder } from "../src/agent/context/context-builder";
import type { AgentMessage } from "../src/agent/run/state";
import { RunStore } from "../src/agent/run/store";

function msg(content: string, role: AgentMessage["role"] = "user"): AgentMessage {
  return { id: crypto.randomUUID(), role, content, createdAt: Date.now() };
}
const options = { contextWindow: 1536, enableMemoryRecall: false };
const longAnswer = () => msg("细节".repeat(5000), "assistant");

test("R4 multi-turn follow-ups stay bounded across repeated checkpoints without crashing", () => {
  const state = new RunStore().create({ input: [] });
  state.messages = [msg("分析订单流水"), msg("按地区分组"), msg("不要提交结果"), longAnswer(), msg("继续")];
  state.compactionSummary = contextBuilder.build(state, undefined, options).budget.compaction.summary;
  for (const step of ["请生成报告", "请总结分析结果", "再检查一遍", "改成 Markdown 表格"]) {
    state.messages.push(msg(step), longAnswer(), msg("好的"));
    const ctx = contextBuilder.build(state, undefined, options);
    state.compactionSummary = JSON.parse(JSON.stringify(ctx.budget.compaction.summary));
    expect(ctx.budget.compaction.summary?.initialRequest).toBe("分析订单流水");
    expect(estimateMessagesTokens(ctx.messages)).toBeLessThanOrEqual(1024);
    const prompt = ctx.messages.map((m) => m.content).join("\n");
    expect(prompt).toContain("分析订单流水");
    expect(prompt).toContain(step);
  }
});

test("R4 short instructions between large attachments stay strictly within budget", () => {
  const state = new RunStore().create({ input: [] });
  state.messages = [
    msg("审核月报"),
    msg("必须参考以下材料" + "甲".repeat(1200)),
    msg("不要发送给客户"),
    msg("必须保留以下附录" + "乙".repeat(1200)),
    longAnswer(),
    msg("继续")
  ];
  for (const cold of [false, true]) {
    const ctx = contextBuilder.build(state, undefined, { ...options, contextWindow: 2048 });
    const prompt = ctx.messages.map((m) => m.content).join("\n");
    expect(prompt).toContain("审核月报");
    expect(prompt).toContain("不要发送给客户");
    expect(estimateMessagesTokens(ctx.messages)).toBeLessThanOrEqual(1536);
    if (!cold) {
      state.compactionSummary = JSON.parse(JSON.stringify(ctx.budget.compaction.summary));
      state.messages = state.messages.slice(-1);
    }
  }
});

test("R4 single long user turn retains head and tail without mutating source message", () => {
  const state = new RunStore().create({ input: [] });
  const original =
    "分析这份资料。" + "甲".repeat(1300) + "。中间细节。" + "乙".repeat(1300) + "。请给建议。";
  state.messages = [msg(original)];
  for (const build of ["build", "buildSimple"] as const) {
    const ctx = contextBuilder[build](state, undefined, options);
    const prompt = ctx.messages.map((m) => m.content).join("\n");
    expect(prompt).toContain("分析这份资料");
    expect(prompt).toContain("请给建议");
    expect(estimateMessagesTokens(ctx.messages)).toBeLessThanOrEqual(1024);
    expect(state.messages[0]!.content).toBe(original);
  }
});

test("R4 checkpoint size is bounded when archiving huge inputs", () => {
  const rules = Array.from({ length: 28 }, (_, i) =>
    msg("必须保留" + i + "号附录" + "甲".repeat(1000))
  );
  const messages = [msg("检查附录"), ...rules, msg(rules[0]!.content), longAnswer(), msg("继续")];
  const { summary } = compactMessages(messages, { messageBudgetTokens: 1000 });
  const json = JSON.stringify(summary);
  expect(json.length).toBeLessThan(8000);
  expect(json).not.toContain("甲".repeat(500));
});

test("R4 thread compaction summary renders safely within tight 1536 window", () => {
  const state = new RunStore().create({ input: [] });
  state.compactionSummary = normalizeCompactionSummary({
    mode: "fallback",
    semantic: {
      currentTask: "审核月报",
      constraints: ["必须参考以下材料" + "甲".repeat(1200), "不要发送给客户"],
      progress: ["已检查目录结构"], requirements: [], pending: []
    },
    facts: {
      filesTouched: ["README.md"],
      openIssues: [], artifactRefs: [], completedActions: [], deniedActions: []
    },
    recentUserInputs: [],
    initialRequest: "审核月报",
    messageCount: 3,
    updatedAt: 1
  });
  state.messages = [msg("必须用中文。" + "分析数据".repeat(500)), longAnswer(), msg("请生成报告")];
  const ctx = contextBuilder.build(state, undefined, options);
  const prompt = ctx.messages.map((m) => m.content).join("\n");
  expect(prompt).toContain("审核月报");
  expect(prompt).toContain("不要发送给客户");
  expect(prompt).toContain("请生成报告");
  expect(estimateMessagesTokens(ctx.messages)).toBeLessThanOrEqual(1024);
});

test("R4 ordinary words containing 别 inside long text fit budget cleanly", () => {
  const state = new RunStore().create({ input: [] });
  state.messages = [msg("请分别识别以下内容的类别：" + "甲".repeat(3000) + "。请别上传文件。")];
  const ctx = contextBuilder.build(state, undefined, options);
  const prompt = ctx.messages.map((m) => m.content).join("\n");
  expect(prompt).toContain("请分别识别以下内容的类别");
  expect(prompt).toContain("请别上传文件");
  expect(estimateMessagesTokens(ctx.messages)).toBeLessThanOrEqual(1024);
});
