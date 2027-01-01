import { afterEach, beforeEach, describe, expect, test } from "bun:test";
import { withLocale } from "../src/i18n/locale";
import { EventBus } from "../src/events/bus";
import { AgentRunner } from "../src/agent/runner";
import { RunStore } from "../src/agent/run/store";
import { checkBudgets } from "../src/agent/loop/budgets";
import { collectModelResult } from "../src/agent/inference/output-parser";
import { DEFAULT_BUDGETS, createDefaultCounters, type RunState } from "../src/agent/run/state";
import { modelRouter } from "../src/models/router";
import type { ZoraEvent } from "../src/events/protocol";
import { getWorkspaceRoot, setWorkspaceRoot } from "../src/host";
import fs from "fs";
import os from "os";
import path from "path";

function makeRunner() {
  const events = new EventBus();
  const collected: ZoraEvent[] = [];
  events.subscribe((e) => {
    collected.push(e);
  });
  const runner = new AgentRunner({ events, eventDelayMs: 0 });
  return { runner, events, collected };
}

describe("budgets", () => {
  test("fails when steps exceed max", () => {
    const state = {
      budgets: { ...DEFAULT_BUDGETS, maxSteps: 2 },
      counters: { steps: 2, toolCalls: 0, modelCalls: 0, startedAt: Date.now() }
    } as RunState;
    const result = withLocale("zh", () => checkBudgets(state));
    expect(result.ok).toBe(false);
    expect(result.reason).toContain("执行步数");
    expect(withLocale("en", () => checkBudgets(state)).reason).toContain("Execution steps");
  });

  test("ok within limits", () => {
    const state = {
      budgets: DEFAULT_BUDGETS,
      counters: createDefaultCounters()
    } as RunState;
    expect(checkBudgets(state).ok).toBe(true);
  });
});

describe("output_parser", () => {
  test("parses structured toolCall stream events", async () => {
    async function* stream() {
      yield {
        toolCall: { id: "provider_reuses_this_id", name: "file_read", arguments: { path: "README.md" } },
        done: false
      };
      yield { done: true };
    }
    const result = await collectModelResult(stream(), { runId: "run_test" });
    expect(result.type).toBe("tool_call");
    if (result.type === "tool_call") {
      const again = await collectModelResult(stream(), { runId: "run_test" });
      expect(result.toolCalls[0]!.id).toMatch(/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/);
      expect(again.type === "tool_call" && again.toolCalls[0]!.id !== result.toolCalls[0]!.id).toBe(true);
      expect(result.toolCalls[0]!.toolName).toBe("file_read");
      expect((result.toolCalls[0]!.input as { path: string }).path).toBe("README.md");
    }
  });

  test("parses tool_call text markers", async () => {
    async function* stream() {
      yield {
        text: `<<<tool_call>>>\n{"name":"shell_run","input":{"command":"echo hi"}}\n<<<end>>>`,
        done: false
      };
      yield { done: true };
    }
    const result = await collectModelResult(stream(), { runId: "run_test" });
    expect(result.type).toBe("tool_call");
    if (result.type === "tool_call") {
      expect(result.toolCalls[0]!.toolName).toBe("shell_run");
    }
  });

  test("final text when no tool", async () => {
    async function* stream() {
      yield { text: "Hello ", done: false };
      yield { text: "world", done: false };
      yield { done: true };
    }
    const deltas: string[] = [];
    const result = await collectModelResult(stream(), {
      runId: "run_test",
      onDelta: (_id, d) => {
        deltas.push(d);
      }
    });
    expect(result.type).toBe("final");
    if (result.type === "final") {
      expect(result.text).toBe("Hello world");
    }
    expect(deltas.join("")).toBe("Hello world");
  });

  test("forwards reasoning chunks", async () => {
    async function* stream() {
      yield { reasoning: "想一想…", done: false };
      yield { text: "答案", done: false };
      yield { done: true };
    }
    const reasons: string[] = [];
    const result = await collectModelResult(stream(), {
      runId: "run_test",
      onReasoningDelta: (d) => {
        reasons.push(d);
      }
    });
    expect(result.type).toBe("final");
    expect(reasons).toEqual(["想一想…"]);
  });
});

describe("agent loop happy path", () => {
  let tmpDir: string;

  beforeEach(() => {
    modelRouter.activateEndpoint("mock-backend");
    tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "zora-loop-"));
    setWorkspaceRoot(tmpDir);
  });

  afterEach(() => {
    setWorkspaceRoot(null);
    if (fs.existsSync(tmpDir)) {
      fs.rmSync(tmpDir, { recursive: true, force: true });
    }
  });

  test("text-only run completes with streaming events", async () => {
    const { runner, collected } = makeRunner();
    const state = runner.createRun({
      input: [{ type: "text", text: "你好，介绍一下你自己" }],
      privacyMode: "local_only"
    });

    await runner.startRun(state.id);

    const final = runner.getRun(state.id);
    expect(final?.status).toBe("completed");
    expect(collected.some((e) => e.type === "run.started")).toBe(true);
    // Simple route: mock with thinking=off emits no reasoning; still completes
    const route = collected.find(
      (e) =>
        e.type === "step.finished" &&
        (e.payload as { step_name?: string })?.step_name === "task_route"
    );
    expect((route?.payload as { complexity?: string })?.complexity).toBe("simple");
    // Mock honors thinking=off → no reasoning chunks (if model did, UI would show 思考中)
    expect(collected.some((e) => e.type === "reasoning.started")).toBe(false);
    expect(collected.some((e) => e.type === "message.delta")).toBe(true);
    expect(collected.some((e) => e.type === "run.completed")).toBe(true);
    expect(collected.some((e) => e.type === "tool.requested")).toBe(false);
  });

  test("when model streams reasoning, runner emits reasoning events", async () => {
    const { runner, collected } = makeRunner();
    // Complex tool path: mock emits reasoning before tool_call
    const tmp = `reason_probe_${Date.now()}.txt`;
    const abs = path.join(getWorkspaceRoot(), tmp);
    fs.writeFileSync(abs, "x");
    try {
      const state = runner.createRun({
        input: [{ type: "text", text: `read ${tmp}` }],
        privacyMode: "local_only"
      });
      await runner.startRun(state.id);
      expect(collected.some((e) => e.type === "reasoning.message.delta")).toBe(true);
      expect(collected.some((e) => e.type === "reasoning.started")).toBe(true);
    } finally {
      if (fs.existsSync(abs)) fs.unlinkSync(abs);
    }
  });

  test("low-risk tool call loops: tool then final", async () => {
    const { runner, collected } = makeRunner();
    const tmp = `agent_loop_tmp_${Date.now()}.txt`;
    const abs = path.join(getWorkspaceRoot(), tmp);
    fs.writeFileSync(abs, "loop-content");

    try {
      const state = runner.createRun({
        input: [{ type: "text", text: `read ${tmp}` }],
        privacyMode: "local_only"
      });

      await runner.startRun(state.id);

      const final = runner.getRun(state.id);
      expect(final?.status).toBe("completed");
      expect(final?.observations.some((o) => o.kind === "tool_result")).toBe(true);
      expect(collected.some((e) => e.type === "tool.requested")).toBe(true);
      expect(collected.some((e) => e.type === "tool.completed")).toBe(true);
      expect(collected.some((e) => e.type === "run.completed")).toBe(true);
      // At least two model turns (tool + final)
      expect(final!.counters.modelCalls).toBeGreaterThanOrEqual(2);
    } finally {
      if (fs.existsSync(abs)) fs.unlinkSync(abs);
    }
  });

  test("high-risk tool pauses for approval then resumes", async () => {
    const { runner, collected } = makeRunner();
    const state = runner.createRun({
      input: [{ type: "text", text: "run echo hello-zora-loop" }],
      privacyMode: "local_only"
    });

    await runner.startRun(state.id);
    let current = runner.getRun(state.id);
    expect(current?.status).toBe("waiting_for_approval");
    expect(current?.pendingApprovalId).toBeDefined();
    expect(collected.some((e) => e.type === "approval.requested")).toBe(true);

    const approvalId = current!.pendingApprovalId!;
    await runner.resolveApproval(approvalId, "approved");

    current = runner.getRun(state.id);
    expect(current?.status).toBe("completed");
    expect(collected.some((e) => e.type === "approval.resolved")).toBe(true);
    expect(collected.some((e) => e.type === "tool.completed")).toBe(true);
    expect(collected.some((e) => e.type === "run.completed")).toBe(true);
  });

  test("denied approval records observation and completes", async () => {
    const { runner, collected } = makeRunner();
    const state = runner.createRun({
      input: [{ type: "text", text: "run rm -rf /tmp/should-not-run" }],
      privacyMode: "local_only"
    });

    await runner.startRun(state.id);
    const approvalId = runner.getRun(state.id)!.pendingApprovalId!;
    await runner.resolveApproval(approvalId, "denied");

    const final = runner.getRun(state.id);
    expect(final?.status).toBe("completed");
    expect(final?.observations.some((o) => o.kind === "user_denied")).toBe(true);
    expect(collected.some((e) => e.type === "tool.denied")).toBe(true);
    expect(collected.some((e) => e.type === "run.completed")).toBe(true);
  });

  test("cancel stops run", async () => {
    const { runner } = makeRunner();
    const state = runner.createRun({
      input: [{ type: "text", text: "hello" }],
      privacyMode: "local_only"
    });
    runner.cancelRun(state.id);
    await runner.startRun(state.id);
    expect(runner.getRun(state.id)?.status).toBe("cancelled");
  });

  test("pause stops the active stream and resume continues the same session", async () => {
    const { runner, collected } = makeRunner();
    const state = runner.createRun({
      input: [{ type: "text", text: "tell me a short story" }],
      privacyMode: "local_only"
    });

    const execution = runner.startRun(state.id);
    await new Promise((resolve) => setTimeout(resolve, 5));
    expect(runner.getRun(state.id)?.status).toBe("running");

    runner.pauseRun(state.id);
    await execution;
    expect(runner.getRun(state.id)?.status).toBe("paused");
    expect(collected.some((event) => event.type === "run.completed")).toBe(false);

    await runner.resumeRun(state.id);
    expect(runner.getRun(state.id)?.status).toBe("completed");
  });

  test("pins a model to one session without changing the global default", () => {
    const { runner } = makeRunner();
    const state = runner.createRun({
      input: [{ type: "text", text: "model preference" }]
    });

    runner.setRunModel(state.id, "mock-backend");
    expect(runner.getRun(state.id)?.modelId).toBe("mock-backend");
    expect(modelRouter.getActiveBackend().id).toBe("mock-backend");
  });
});

describe("run store", () => {
  test("create and update status", () => {
    const store = new RunStore();
    const state = store.create({
      input: [{ type: "text", text: "store test" }]
    });
    expect(state.status).toBe("pending");
    store.setStatus(state.id, "running");
    expect(store.get(state.id)?.status).toBe("running");
  });
});
