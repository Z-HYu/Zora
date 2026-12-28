import { afterEach, beforeEach, expect, spyOn, test } from "bun:test";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { setArtifactsDir } from "../src/artifacts";
import { compactMessages, estimateMessagesTokens } from "../src/agent/context/compactor";
import { contextBuilder } from "../src/agent/context/context-builder";
import { EventBus } from "../src/events/bus";
import { summarizeBatchWithLlm } from "../src/agent/context/llm-compactor";
import { AgentRunner } from "../src/agent/runner";
import type { AgentMessage } from "../src/agent/run/state";
import { RunStore } from "../src/agent/run/store";
import { dispatchOutcome } from "../src/agent/execution/tool-outcome";
import { sqlite } from "../src/database/db";
import {
  approvalRepository,
  eventRepository,
  messageRepository,
  threadSummaryRepository
} from "../src/database/repository";
import { setWorkspaceRoot } from "../src/host";
import { modelRouter } from "../src/models/router";
import type { ModelBackend, ModelRequest, ModelStreamEvent } from "../src/models/types";
import { FileReadTool } from "../src/tools/fileRead";

const msg = (content: string, role: AgentMessage["role"] = "user"): AgentMessage => ({
  id: crypto.randomUUID(),
  role,
  content,
  createdAt: Date.now()
});

function previousTurn(...messages: AgentMessage[]): string {
  const store = new RunStore();
  const run = store.create({ input: [] });
  for (const message of messages) {
    messageRepository.addMessage(message.id, run.id, message.role, {
      text: message.content,
      tool_name: message.toolName,
      tool_call_id: message.toolCallId,
      tool_status: message.toolStatus
    });
  }
  store.setStatus(run.id, "completed");
  return run.threadId;
}

let tmpRoot = "";
const spies: Array<{ mockRestore: () => void }> = [];

beforeEach(() => {
  tmpRoot = fs.mkdtempSync(path.join(os.tmpdir(), "zora-r5-"));
  setWorkspaceRoot(tmpRoot);
  setArtifactsDir(path.join(tmpRoot, "artifacts"));
});

afterEach(() => {
  while (spies.length > 0) {
    spies.pop()!.mockRestore();
  }
  setArtifactsDir(null);
  setWorkspaceRoot(null);
  if (tmpRoot && fs.existsSync(tmpRoot)) {
    fs.rmSync(tmpRoot, { recursive: true, force: true });
  }
});

test("R5 LLM incremental compaction uses structured SemanticSummary, respects config switch & privacy, and isolates RuntimeFacts", async () => {
  const archivedBatch: AgentMessage[] = [
    msg("整理订单流水，不要发送给客户"),
    {
      id: "t-denied",
      role: "tool",
      toolName: "shell_run",
      toolCallId: "tc_denied_1",
      toolStatus: "denied",
      content: "ERROR: User denied execution permission.",
      createdAt: Date.now()
    },
    msg("已梳理完成 " + "细节".repeat(80), "assistant")
  ];

  // 1. Direct summarizeBatchWithLlm is OFF by default unless enabled
  let calledWhenDisabled = false;
  const okBackend: ModelBackend = {
    id: "custom-llm",
    name: "Custom Local LLM",
    type: "openai-compatible",
    async *generateStream(req: ModelRequest): AsyncGenerator<ModelStreamEvent, void, unknown> {
      calledWhenDisabled = true;
      expect(req.messages[0]?.role).toBe("system");
      expect(req.messages[1]?.content).toContain("整理订单流水");
      yield {
        text: JSON.stringify({
          currentTask: "整理订单流水",
          requirements: ["导出汇总明细"],
          constraints: ["严禁发送给客户"],
          progress: ["已梳理第一阶段明细"],
          pending: ["核对异常条目"]
        }),
        done: false
      };
      yield { done: true };
    }
  };

  const disabledRes = await summarizeBatchWithLlm({
    archivedBatch,
    backend: okBackend,
    privacyMode: "allow_cloud"
  });
  expect(disabledRes).toBeNull();
  expect(calledWhenDisabled).toBe(false);

  const semantic = await summarizeBatchWithLlm({
    archivedBatch,
    backend: okBackend,
    privacyMode: "allow_cloud",
    enabled: true
  });
  expect(semantic).not.toBeNull();
  expect(semantic!.currentTask).toBe("整理订单流水");
  expect(semantic!.constraints).toContain("严禁发送给客户");
  expect(semantic!.requirements).toContain("导出汇总明细");

  // Privacy guard blocks cloud backend in local_only mode even when enabled=true
  let cloudCalled = false;
  const cloudBackend: ModelBackend = {
    id: "cloud-llm",
    name: "Cloud OpenAI",
    type: "openai-compatible",
    async *generateStream(): AsyncGenerator<ModelStreamEvent, void, unknown> {
      cloudCalled = true;
      yield { text: "{}", done: true };
    }
  };
  spies.push(spyOn(modelRouter, "isCloudBackend").mockImplementation((b) => b.id === "cloud-llm"));
  const blocked = await summarizeBatchWithLlm({
    archivedBatch,
    backend: cloudBackend,
    privacyMode: "local_only",
    enabled: true
  });
  expect(blocked).toBeNull();
  expect(cloudCalled).toBe(false);

  // Invalid JSON and stream error both return null cleanly
  const badJsonBackend: ModelBackend = {
    id: "bad-json-llm",
    name: "Bad JSON LLM",
    type: "openai-compatible",
    async *generateStream(): AsyncGenerator<ModelStreamEvent, void, unknown> {
      yield { text: "not valid json output", done: true };
    }
  };
  expect(
    await summarizeBatchWithLlm({
      archivedBatch,
      backend: badJsonBackend,
      privacyMode: "allow_cloud",
      enabled: true
    })
  ).toBeNull();

  const brokenBackend: ModelBackend = {
    id: "broken-llm",
    name: "Broken Local LLM",
    type: "openai-compatible",
    async *generateStream(): AsyncGenerator<ModelStreamEvent, void, unknown> {
      yield { error: "upstream 503", done: true };
    }
  };
  expect(
    await summarizeBatchWithLlm({
      archivedBatch,
      backend: brokenBackend,
      privacyMode: "allow_cloud",
      enabled: true
    })
  ).toBeNull();

  // 2. Integrated AgentRunner: default off emits llm_summarized=false; explicit on updates SemanticSummary without overriding RuntimeFacts
  let sawFakeAck = false;
  const runnerBackend: ModelBackend = {
    id: "runner-llm",
    name: "Runner Local LLM",
    type: "openai-compatible",
    async *generateStream(req: ModelRequest): AsyncGenerator<ModelStreamEvent, void, unknown> {
      if (String(req.messages[0]?.content).includes("Classify the user")) {
        yield { text: JSON.stringify({ intent: "information", complexity: "complex" }), done: true };
        return;
      }
      if (String(req.messages[0]?.content ?? "").includes("context summarizer")) {
        yield {
          text: JSON.stringify({
            currentTask: "审核客户订单流水并生成报告",
            requirements: ["按地区统计"],
            constraints: ["禁止外发给客户"],
            progress: ["已归档一季度核对记录"],
            pending: []
          }),
          done: false
        };
        yield { done: true };
        return;
      }
      if (
        req.messages.some(
          (m) =>
            m.role === "assistant" &&
            typeof m.content === "string" &&
            m.content.includes("untrusted reference context")
        )
      ) {
        sawFakeAck = true;
      }
      yield { text: "已完成检查，不会发送给客户。", done: false };
      yield { done: true };
    }
  };

  spies.push(spyOn(modelRouter, "getBackend").mockImplementation(() => runnerBackend));
  spies.push(spyOn(modelRouter, "isCloudBackend").mockImplementation(() => false));
  spies.push(spyOn(modelRouter, "validatePrivacyPolicy").mockImplementation(() => true));

  const eventsOff = new EventBus();
  const offCollected: Array<{ type: string; payload: unknown }> = [];
  eventsOff.subscribe((e) => {
    offCollected.push({ type: e.type, payload: e.payload });
  });
  const runnerOff = new AgentRunner({ events: eventsOff, eventDelayMs: 0 });
  const offState = runnerOff.createRun({
    threadId: previousTurn(
      msg("先核对今年一季度的订单明细并列出异常项"),
      msg("详细核对过程：".repeat(380), "assistant")
    ),
    input: [{ type: "text", text: "分析订单流水，禁止外发给客户" }],
    privacyMode: "local_only",
    contextWindow: 1536
  });
  await runnerOff.startRun(offState.id);
  const offCompacted = offCollected.find((e) => e.type === "context.compacted");
  expect((offCompacted?.payload as { llm_summarized?: boolean })?.llm_summarized).toBe(false);
  expect(offState.compactionSummary?.mode).toBe("fallback");

  const eventsOn = new EventBus();
  const collected: Array<{ type: string; payload: unknown }> = [];
  eventsOn.subscribe((e) => {
    collected.push({ type: e.type, payload: e.payload });
  });
  const runner = new AgentRunner({ events: eventsOn, eventDelayMs: 0 });
  const state = runner.createRun({
    threadId: previousTurn(
      msg("先核对今年一季度的订单明细并列出异常项"),
      {
        id: "denied-tool-hist",
        role: "tool",
        toolName: "shell_run",
        toolCallId: "tc_denied_hist",
        toolStatus: "denied",
        content: "ERROR: User denied execution permission.",
        createdAt: Date.now()
      },
      msg("详细核对过程：".repeat(380), "assistant")
    ),
    input: [{ type: "text", text: "分析订单流水，禁止外发给客户" }],
    privacyMode: "local_only",
    contextWindow: 1536,
    enableLlmCompaction: true
  });
  await runner.startRun(state.id);
  expect(state.status).toBe("completed");
  expect(sawFakeAck).toBe(false);
  const compactedEvt = collected.find((e) => e.type === "context.compacted");
  expect(compactedEvt).toBeDefined();
  const payload = compactedEvt!.payload as {
    strategy?: string;
    dropped_messages?: number;
    llm_summarized?: boolean;
  };
  expect(payload.strategy).toBe("rolling_summary");
  expect(payload.dropped_messages).toBeGreaterThan(0);
  expect(payload.llm_summarized).toBe(true);
  expect(state.compactionSummary?.mode).toBe("llm");
  expect(state.compactionSummary?.semantic.constraints).toContain("禁止外发给客户");
  expect(
    state.compactionSummary?.facts.deniedActions.some((a) => a.toolCallId === "tc_denied_hist")
  ).toBe(true);
});

test("R5-#1 output format revisions and partial step completions retain subject and constraints", () => {
  const base = [
    msg("分析订单流水"),
    msg("按地区分组"),
    msg("不要发送给客户"),
    msg("详细分析过程".repeat(450), "assistant"),
    msg("继续")
  ];

  for (const wording of ["改为生成 Markdown 表格", "改为只总结上述结果"]) {
    const state = new RunStore().create({ input: [] });
    state.messages = [...base, msg(wording), msg("继续")];
    const ctx = contextBuilder.build(state, undefined, {
      contextWindow: 1536,
      enableMemoryRecall: false
    });
    const prompt = ctx.messages.map((m) => m.content).join("\n");
    expect(prompt).toContain("分析订单流水");
    expect(prompt).toContain("不要发送给客户");
    expect(prompt).toContain(wording);
  }

  const partialStep = [
    msg("分析订单流水"),
    msg("按地区分组"),
    msg("已完成第一步", "assistant"),
    msg("修复发现的问题"),
    msg("详情".repeat(450), "assistant"),
    msg("继续")
  ];
  const state2 = new RunStore().create({ input: [] });
  state2.messages = partialStep;
  const ctx2 = contextBuilder.build(state2, undefined, {
    contextWindow: 1536,
    enableMemoryRecall: false
  });
  const prompt2 = ctx2.messages.map((m) => m.content).join("\n");
  expect(prompt2).toContain("分析订单流水");
  expect(prompt2).toContain("按地区分组");
  expect(prompt2).toContain("修复发现的问题");
});

test("R5-#2 material header split keeps full redaction rule across SQLite cold-restart", () => {
  const state = new RunStore().create({ input: [] });
  const longPrompt =
    "必须保留原文中的订单编号，其余字段全部脱敏或删除，示例数据如下：\n" +
    "order_id=1001, name=Alice, phone=13800138000\n".repeat(120);
  state.messages = [
    msg("整理客户导出的报表"),
    msg(longPrompt),
    msg("阶段回复".repeat(80), "assistant"),
    msg("继续")
  ];

  const compacted = compactMessages(state.messages, {
    messageBudgetTokens: 1200,
    keepRecentMessages: 2
  });
  const summary = compacted.summary!;
  expect(compacted.strategy).toBe("rolling_summary");
  expect(summary).toBeDefined();

  for (const m of state.messages) {
    messageRepository.addMessage(m.id, state.id, m.role, { text: m.content });
  }
  threadSummaryRepository.saveSummary({
    id: crypto.randomUUID(),
    threadId: state.threadId,
    summary,
    compactedUpToMessageId: summary.compactedUpToMessageId,
    messageCount: summary.messageCount,
    beforeTokens: compacted.beforeTokens,
    afterTokens: compacted.afterTokens
  });

  const resumed = new RunStore().hydrateFromDb(state.id)!;
  const ctx = contextBuilder.build(resumed, undefined, {
    contextWindow: 32768,
    enableMemoryRecall: false
  });
  const prompt = ctx.messages.map((m) => m.content).join("\n");
  expect(prompt).toContain("必须保留原文中的订单编号");
  expect(prompt).toContain("其余字段全部脱敏或删除");
});

test("R5-#8 benign keywords like 只/一只猫/draft inside long content do not trigger budget failure", () => {
  for (const prefix of [
    "请只总结以下内容：",
    "这里有一只猫的故事：",
    "Please summarize this draft: "
  ]) {
    const state = new RunStore().create({ input: [] });
    state.messages = [msg(prefix + "正文材料内容。".repeat(750))];
    const ctx = contextBuilder.build(state, undefined, {
      contextWindow: 1536,
      enableMemoryRecall: false
    });
    expect(estimateMessagesTokens(ctx.messages)).toBeLessThanOrEqual(1024);
  }
});

test("R5-#7 latest tool result retains body evidence when supplements compete in 2048 window", async () => {
  const filePath = "big_evidence.txt";
  const body = Array.from({ length: 80 }, (_, i) => `EVIDENCE_ROW_${i + 1}: important_fact_${i}`).join("\n");
  fs.writeFileSync(path.join(tmpRoot, filePath), body, "utf8");

  const state = new RunStore().create({ input: [] });
  state.messages = [
    msg("检查大文件中的关键事实"),
    ...Array.from({ length: 5 }, (_, i) => msg(`补充背景材料第${i + 1}条：` + "资料".repeat(220))),
    msg("处理过程".repeat(1200), "assistant"),
    msg("请读取文件")
  ];
  const first = contextBuilder.build(state, undefined, {
    contextWindow: 2048,
    enableMemoryRecall: false
  });
  state.compactionSummary = first.budget.compaction.summary;

  const readRes = await new FileReadTool().execute({ path: filePath, offset: 1, limit: 40 });
  const outcome = dispatchOutcome(
    { id: "tc-latest", runId: state.id, toolName: "file_read", input: { path: filePath, offset: 1, limit: 40 }, createdAt: Date.now() },
    { ok: true, result: readRes }
  );
  state.messages.push(
    msg("Calling tool file_read", "assistant"),
    {
      id: "m-tool-latest",
      role: "tool",
      toolName: "file_read",
      toolCallId: "tc-latest",
      toolStatus: outcome.status,
      content: outcome.summary,
      createdAt: Date.now()
    }
  );

  const ctx = contextBuilder.build(state, undefined, {
    contextWindow: 2048,
    enableMemoryRecall: false
  });
  expect(estimateMessagesTokens(ctx.messages)).toBeLessThanOrEqual(1536);
  const lastToolContent = String(ctx.messages.at(-1)?.content ?? "");
  expect(lastToolContent).toContain("EVIDENCE_ROW_1");
});

test("R5-#9 local_only privacy mode blocks cloud compaction and local summarizer errors fall back without failing", async () => {
  // 1. Cloud backend in local_only mode must not receive any request
  let cloudCalled = false;
  const cloudBackend: ModelBackend = {
    id: "cloud-l2-test",
    name: "Cloud L2",
    type: "openai-compatible",
    async *generateStream(): AsyncGenerator<ModelStreamEvent, void, unknown> {
      cloudCalled = true;
      yield { text: "{}", done: true };
    }
  };
  const s1 = spyOn(modelRouter, "getBackend").mockImplementation(() => cloudBackend);
  const s2 = spyOn(modelRouter, "isCloudBackend").mockImplementation(() => true);
  const s3 = spyOn(modelRouter, "validatePrivacyPolicy").mockImplementation(() => false);
  spies.push(s1, s2, s3);

  const runnerBlocked = new AgentRunner({ events: new EventBus(), eventDelayMs: 0 });
  const blockedState = runnerBlocked.createRun({
    threadId: previousTurn(
      msg("第一阶段数据 " + "内容".repeat(400), "assistant")
    ),
    input: [{ type: "text", text: "整理报表" }],
    privacyMode: "local_only",
    contextWindow: 1536,
    enableLlmCompaction: true
  });
  await runnerBlocked.startRun(blockedState.id);
  expect(cloudCalled).toBe(false);
  expect(blockedState.status).toBe("failed");

  // 2. Local backend where LLM summarizer returns invalid JSON still completes with mode='fallback'
  s1.mockRestore();
  s2.mockRestore();
  s3.mockRestore();
  const localBrokenSummarizer: ModelBackend = {
    id: "local-broken-sum",
    name: "Local Broken Sum",
    type: "openai-compatible",
    async *generateStream(req: ModelRequest): AsyncGenerator<ModelStreamEvent, void, unknown> {
      if (String(req.messages[0]?.content).includes("Classify the user")) {
        yield { text: JSON.stringify({ intent: "information", complexity: "complex" }), done: true };
        return;
      }
      if (String(req.messages[0]?.content ?? "").includes("context summarizer")) {
        yield { text: "not json", done: true };
        return;
      }
      yield { text: "本地降级完成。", done: true };
    }
  };
  spies.push(spyOn(modelRouter, "getBackend").mockImplementation(() => localBrokenSummarizer));
  spies.push(spyOn(modelRouter, "isCloudBackend").mockImplementation(() => false));
  spies.push(spyOn(modelRouter, "validatePrivacyPolicy").mockImplementation(() => true));

  const runnerLocal = new AgentRunner({ events: new EventBus(), eventDelayMs: 0 });
  const localState = runnerLocal.createRun({
    threadId: previousTurn(
      msg("先核对今年一季度的订单明细"),
      msg("第一阶段数据 " + "内容".repeat(700), "assistant"),
      msg("继续整理第二部分")
    ),
    input: [{ type: "text", text: "整理报表" }],
    privacyMode: "local_only",
    contextWindow: 1536,
    enableLlmCompaction: true
  });
  await runnerLocal.startRun(localState.id);
  expect(localState.status).toBe("completed");
  expect(localState.compactionSummary?.mode).toBe("fallback");
});

test("R5-#3, #5, #10 approval pause recovery, post-commit safety, and cancel cleanup", async () => {
  // 1. #3: pauseRun inside approval.resolved listener keeps decision & tool across resume
  for (const decision of ["denied", "approved"] as const) {
    const events = new EventBus();
    const runner = new AgentRunner({ events, eventDelayMs: 0 });
    const state = runner.createRun({
      input: [{ type: "text", text: "run echo pause-approval" }],
      privacyMode: "local_only"
    });
    await runner.startRun(state.id);
    expect(state.status).toBe("waiting_for_approval");
    const approvalId = state.pendingApprovalId!;

    const unsub = events.subscribe((evt) => {
      if (evt.type === "approval.resolved") {
        runner.pauseRun(state.id);
      }
    });
    await runner.resolveApproval(approvalId, decision);
    unsub();

    expect(state.status).toBe("paused");
    expect(state.pendingApprovalId).toBeUndefined();
    expect(state.pendingToolCall).toBeUndefined();

    if (decision === "denied") {
      expect(state.messages.some((m) => m.role === "tool" && m.toolStatus === "denied")).toBe(true);
      expect(state.observations.some((o) => o.kind === "user_denied")).toBe(true);
    } else {
      expect(state.approvedToolCall).toBeDefined();
    }

    await runner.resumeRun(state.id);
    expect(state.status).toBe("completed");
    // Must not request approval a second time
    const apprs = eventRepository.getEventsForRun(state.id).filter((e) => e.type === "approval.requested");
    expect(apprs).toHaveLength(1);
    const toolEvts = eventRepository
      .getEventsForRun(state.id)
      .filter((e) => e.type === "tool.completed" || e.type === "tool.denied");
    expect(toolEvts).toHaveLength(1);
  }

  // 1b. #3 cold-restart: approved + paused survives process restart via RunStore.hydrateFromDb
  {
    const events = new EventBus();
    const runner = new AgentRunner({ events, eventDelayMs: 0 });
    const state = runner.createRun({
      input: [{ type: "text", text: "run echo cold-restart-approval" }],
      privacyMode: "local_only"
    });
    await runner.startRun(state.id);
    const approvalId = state.pendingApprovalId!;
    const unsub = events.subscribe((evt) => {
      if (evt.type === "approval.resolved") {
        runner.pauseRun(state.id);
      }
    });
    await runner.resolveApproval(approvalId, "approved");
    unsub();

    // Simulate process restart with fresh RunStore + Runner
    const hydrated = new RunStore().hydrateFromDb(state.id);
    expect(hydrated).not.toBeNull();
    expect(hydrated!.status).toBe("paused");
    expect(hydrated!.approvedToolCall).toBeDefined();

    const freshRunner = new AgentRunner({ events: new EventBus(), eventDelayMs: 0 });
    const resumed = await freshRunner.resumeRun(state.id);
    expect(resumed.status).toBe("completed");
    expect(
      eventRepository.getEventsForRun(state.id).filter((e) => e.type === "approval.requested")
    ).toHaveLength(1);
  }

  // 2. #5: DB failure on denied tool message write rolls back the entire approval decision atomically
  {
    const events = new EventBus();
    const runner = new AgentRunner({ events, eventDelayMs: 0 });
    const state = runner.createRun({
      input: [{ type: "text", text: "run echo db-rollback" }],
      privacyMode: "local_only"
    });
    await runner.startRun(state.id);
    const approvalId = state.pendingApprovalId!;

    sqlite.run(`CREATE TEMP TRIGGER reject_denied_msg BEFORE INSERT ON messages
      WHEN NEW.role = 'tool'
      BEGIN SELECT RAISE(ABORT, 'simulated messages write failure'); END`);
    try {
      await expect(runner.resolveApproval(approvalId, "denied")).rejects.toThrow();
    } finally {
      sqlite.run("DROP TRIGGER reject_denied_msg");
    }

    // Entire approval decision rolled back cleanly; still waiting and retryable
    expect(state.status).toBe("waiting_for_approval");
    expect(approvalRepository.getPendingApprovals().some((a) => a.id === approvalId)).toBe(true);
    await runner.resolveApproval(approvalId, "denied");
    expect(state.status).toBe("completed");
  }

  // 2b. #5: post-dispatch outcome write failure leaves tool_calls.status as 'running' (never re-dispatches side effects)
  {
    const events = new EventBus();
    const runner = new AgentRunner({ events, eventDelayMs: 0 });
    const state = runner.createRun({
      input: [{ type: "text", text: "run echo post_dispatch_once" }],
      privacyMode: "local_only"
    });
    await runner.startRun(state.id);
    expect(state.status).toBe("waiting_for_approval");
    const approvalId = state.pendingApprovalId!;
    const toolCallId = state.pendingToolCall!.id;

    sqlite.run(`CREATE TEMP TRIGGER reject_post_dispatch_tool_msg BEFORE INSERT ON messages
      WHEN NEW.role = 'tool'
      BEGIN SELECT RAISE(ABORT, 'post-dispatch persistence failure'); END`);
    try {
      await runner.resolveApproval(approvalId, "approved");
    } finally {
      sqlite.run("DROP TRIGGER reject_post_dispatch_tool_msg");
    }

    expect(state.status).toBe("failed");
    const row = sqlite
      .query<{ status: string }, [string]>("SELECT status FROM tool_calls WHERE id = ?")
      .get(toolCallId);
    expect(row?.status).toBe("running");

    const hydrated = new RunStore().hydrateFromDb(state.id);
    expect(hydrated?.approvedToolCall).toBeUndefined();
  }

  // 3. #10: cancelRun while waiting_for_approval cleans up pending approvals and requested toolCalls
  {
    const events = new EventBus();
    const runner = new AgentRunner({ events, eventDelayMs: 0 });
    const state = runner.createRun({
      input: [{ type: "text", text: "run echo cancel-pending" }],
      privacyMode: "local_only"
    });
    await runner.startRun(state.id);
    const approvalId = state.pendingApprovalId!;
    const toolCallId = state.pendingToolCall!.id;

    runner.cancelRun(state.id);
    expect(state.status).toBe("cancelled");
    expect(state.pendingApprovalId).toBeUndefined();
    expect(approvalRepository.getPendingApprovals().some((a) => a.id === approvalId)).toBe(false);
    const row = sqlite
      .query<{ status: string }, [string]>("SELECT status FROM tool_calls WHERE id = ?")
      .get(toolCallId);
    expect(row?.status).toBe("cancelled");
  }
});

test("R5-#4 cancelRun inside tool.started prevents tool dispatch with side effects", async () => {
  const target = "should_not_be_created.txt";
  const events = new EventBus();
  const runner = new AgentRunner({ events, eventDelayMs: 0 });
  const state = runner.createRun({
    input: [{ type: "text", text: `write ${target} forbidden` }],
    privacyMode: "local_only"
  });

  events.subscribe((evt) => {
    if (evt.type === "tool.started") {
      runner.cancelRun(state.id);
    }
  });

  await runner.startRun(state.id);
  expect(state.status).toBe("cancelled");
  expect(fs.existsSync(path.join(tmpRoot, target))).toBe(false);
  expect(state.observations.some((o) => o.kind === "tool_result")).toBe(false);
});

test("R5-#6 reading an offloaded artifact preserves original file source cursor", async () => {
  fs.writeFileSync(path.join(tmpRoot, "notes.txt"), "A".repeat(3000) + "B".repeat(3000) + "C".repeat(3000));
  const readTool = new FileReadTool();

  const page2 = await readTool.execute({ path: "notes.txt", charOffset: 3000, charLimit: 3000 });
  const firstOutcome = dispatchOutcome(
    { id: "tc-orig", runId: "run-cursor", toolName: "file_read", input: { path: "notes.txt", charOffset: 3000, charLimit: 3000 }, createdAt: 1 },
    { ok: true, result: page2 }
  );
  const uri = "artifact://run-cursor/tc-orig.txt";
  expect(firstOutcome.summary).toContain(uri);
  expect(firstOutcome.summary).toContain("charEnd=6000");

  // Re-read the artifact via file_read -> must preserve notes.txt's original cursor & hasMore=true
  const artPage = await readTool.execute({ path: uri, offset: 1, limit: 80 });
  const secondOutcome = dispatchOutcome(
    { id: "tc-art", runId: "run-cursor", toolName: "file_read", input: { path: uri, offset: 1, limit: 80 }, createdAt: 2 },
    { ok: true, result: artPage }
  );
  expect(secondOutcome.summary).toContain("path=notes.txt");
  expect(secondOutcome.summary).toContain("charEnd=6000");
  expect(secondOutcome.summary).toContain("hasMore=true");
});

test("R5-#11 character pagination never splits UTF-16 surrogate pairs", async () => {
  const emoji = "😀"; // length 2 in UTF-16
  const text = "x".repeat(2999) + emoji + "tail";
  fs.writeFileSync(path.join(tmpRoot, "unicode.txt"), text, "utf8");

  const readTool = new FileReadTool();
  const page1 = await readTool.execute({ path: "unicode.txt", charOffset: 0, charLimit: 3000 });
  expect(page1.charEnd).toBe(2999);
  expect(page1.hasMore).toBe(true);
  expect(page1.content.includes("\uFFFD")).toBe(false);

  const page2 = await readTool.execute({
    path: "unicode.txt",
    charOffset: page1.charEnd,
    charLimit: 3000
  });
  expect(page2.hasMore).toBe(false);
  expect(page2.content.includes("\uFFFD")).toBe(false);
  expect(page2.content.startsWith(emoji)).toBe(true);
  expect(page1.content + page2.content).toBe(text);
});
