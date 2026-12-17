import { test, expect } from "bun:test";
import { contextBuilder } from "../src/agent/context";
import {
  compactMessages,
  formatCompactionSummary,
  normalizeCompactionSummary
} from "../src/agent/compactor";
import type { AgentMessage } from "../src/agent/state";
import { RunStore } from "../src/agent/store";
import { messageRepository, runSummaryRepository } from "../src/database/repository";

const message = (id: string, role: AgentMessage["role"], content: string): AgentMessage =>
  ({ id, role, content, createdAt: Date.now() });
const history = [
  message("u1", "user", "整理上月财务表"),
  message("a1", "assistant", "已完成。"),
  message("u2", "user", "接下来分析客户流失原因"),
  message("a2", "assistant", "需要什么格式？"),
  message("u3", "user", "请以 Markdown 表格输出"),
  message("u4", "user", "按地区分组"),
  message("u5", "user", "不要修改原文件"),
  message("a3", "assistant", "分析过程".repeat(400)),
  message("u6", "user", "继续")
];
const options = { contextWindow: 1536, enableMemoryRecall: false };

test("R3-3 fallback compaction preserves multi-turn instructions and initial request without regex rules", () => {
  const state = new RunStore().create({ input: [] });
  state.messages = history;
  const ctx = contextBuilder.build(state, undefined, options);
  const summary = ctx.budget.compaction.summary!;
  expect(summary.mode).toBe("fallback");
  expect(summary.initialRequest).toBe("整理上月财务表");
  expect(summary.recentUserInputs.map((u) => u.messageId)).toEqual(["u1", "u2", "u3", "u4", "u5"]);

  const prompt = ctx.messages.map((m) => m.content).join("\n");
  for (const part of ["客户流失原因", "Markdown", "按地区分组", "不要修改原文件"]) {
    expect(prompt).toContain(part);
  }
});

test("R3-4 repeated compaction and SQLite hydration preserve bounded history and legacy compatibility", () => {
  const first = compactMessages(history, { messageBudgetTokens: 450 });
  const messages = [
    ...history,
    message("u7", "user", "加上同比数据"),
    message("a4", "assistant", "细节".repeat(600)),
    message("u8", "user", "继续")
  ];
  const second = compactMessages(messages, {
    messageBudgetTokens: 450,
    existingSummary: first.summary
  });
  const summary = second.summary!;
  const state = new RunStore().create({ input: [] });
  for (const m of messages) messageRepository.addMessage(m.id, state.id, m.role, { text: m.content });
  runSummaryRepository.saveSummary({
    id: crypto.randomUUID(),
    runId: state.id,
    summary,
    compactedUpToMessageId: summary.compactedUpToMessageId,
    messageCount: summary.messageCount,
    beforeTokens: second.beforeTokens,
    afterTokens: second.afterTokens
  });
  const resumed = new RunStore().hydrateFromDb(state.id)!;
  const prompt = contextBuilder.build(resumed, undefined, options).messages.map((m) => m.content).join("\n");
  for (const text of ["客户流失原因", "按地区分组", "Markdown", "不要修改原文件", "加上同比数据"]) {
    expect(prompt.split(text).length).toBe(2);
  }

  // Legacy compaction_summary schema persisted before SemanticSummary refactor must still normalize cleanly
  const legacy = normalizeCompactionSummary({
    goal: "旧任务",
    currentRequest: "旧任务",
    constraints: ["禁止上传"],
    decisions: ["完成初稿"],
    filesTouched: ["README.md"],
    openIssues: [],
    messageCount: 4,
    updatedAt: 1
  })!;
  expect(formatCompactionSummary(legacy)).toContain("Current task: 旧任务");
  expect(formatCompactionSummary(legacy)).toContain("禁止上传");
});

test("R3-5 artifact pages keep the source, cursor, content and call together at 2048 tokens", async () => {
  const { offloadLargeToolOutput } = await import("../src/agent/artifacts");
  const { FileReadTool } = await import("../src/tools/fileRead");
  const { dispatchOutcome } = await import("../src/agent/toolOutcome");
  const uri = offloadLargeToolOutput("page", "original", "file.read", {
    content: "甲".repeat(3000) + "正文起点" + "资".repeat(2992) + "结尾证据" + "未读取"
  }).artifactRelPath!;
  const page = await new FileReadTool().execute({ path: uri, charOffset: 3000, charLimit: 3000 });
  const state = new RunStore().create({ input: [{ type: "text", text: "读取下一页并核对结尾" }] });
  const outcome = dispatchOutcome({
    id: "page-read",
    runId: state.id,
    toolName: "file.read",
    createdAt: Date.now(),
    input: { path: uri, charOffset: 3000, charLimit: 3000 }
  }, { ok: true, result: page });
  state.messages.push(message("call", "assistant", "Calling tool file.read…"), {
    ...message("result", "tool", outcome.summary),
    toolCallId: "page-read",
    toolName: "file.read",
    toolStatus: "completed"
  });
  for (let i = 0; i < 2; i++) {
    const context = contextBuilder.build(state, undefined, { ...options, contextWindow: 2048 });
    state.compactionSummary = context.budget.compaction.summary;
    expect(context.budget.estimatedTokens).toBeLessThanOrEqual(1536);
    expect(context.messages.at(-2)?.role).toBe("assistant");
    for (const marker of [uri, "正文起点", "结尾证据", "charOffset=3000", "charEnd=6000", "hasMore=true"]) {
      expect(context.messages.at(-1)?.content).toContain(marker);
    }
  }
});

test("R3-6 structured tool results retain useful fields under pressure", () => {
  for (const [name, result, markers] of [
    ["file.read", { content: "开头" + "值".repeat(1500) + "结尾", startLine: 8 }, ["开头", "结尾", "startLine=8"]],
    ["shell.run", { exitCode: 2, stdout: "值".repeat(1500) + "last", stderr: "missing dependency" }, ["exitCode=2", "missing dependency", "last"]],
    ["memory.search", { hits: [{ id: "source42", snippet: "匹配片段" + "值".repeat(1500) }] }, ["source42", "匹配片段"]],
    ["file.write", { path: "out.md", success: true, details: "值".repeat(1500) }, ["out.md", "success=true"]],
    ["other", { count: 5, data: "值".repeat(1500) }, ["count", "5"]]
  ] as const) {
    const compacted = compactMessages([
      message("call", "assistant", "Calling tool " + name),
      { ...message("tool", "tool", JSON.stringify(result, null, 2)), toolName: name }
    ], { messageBudgetTokens: 260 });
    expect(compacted.afterTokens).toBeLessThanOrEqual(260);
    for (const marker of markers) expect(compacted.messages[1]!.content).toContain(marker);
  }
});

test("long supporting material leaves recent instructions bounded and within budget", () => {
  const state = new RunStore().create({ input: [] });
  state.messages = ["分析客户流失原因", "不要修改原文件", "按地区分组", "加上" + "很长的资料".repeat(800), "继续"]
    .map((text, i) => message("long-" + i, "user", text));
  const context = contextBuilder.build(state, undefined, options);
  const prompt = context.messages.map((m) => m.content).join("\n");
  for (const text of ["分析客户流失原因", "不要修改原文件", "按地区分组"]) {
    expect(prompt).toContain(text);
  }
  expect(context.budget.estimatedTokens).toBeLessThanOrEqual(1024);
  expect(JSON.stringify(context.budget.compaction.summary!).length).toBeLessThan(2500);
});
