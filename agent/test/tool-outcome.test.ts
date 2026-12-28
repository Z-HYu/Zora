import { expect, test } from "bun:test";
import { AgentRunner } from "../src/agent/runner";
import { EventBus } from "../src/events/bus";
import type { ObservationKind, ToolMessageStatus } from "../src/agent/run/state";
import { sqlite } from "../src/database/db";
import { messageRepository } from "../src/database/repository";
import type { ZoraEvent } from "../src/events/protocol";
import { getSecurityPolicy, setSecurityPolicy } from "../src/security/policy";

async function checkOutcome(
  prompt: string, status: ToolMessageStatus, kind: ObservationKind, timeoutMs = 5000
) {
  const events = new EventBus();
  const collected: ZoraEvent[] = [];
  events.subscribe(e => { collected.push(e); });
  const runner = new AgentRunner({ events, eventDelayMs: 0 });
  const state = runner.createRun({
    input: [{ type: "text", text: prompt }], privacyMode: "local_only",
    budgets: { toolTimeoutMs: timeoutMs }
  });
  await runner.startRun(state.id);
  if (state.pendingApprovalId) {
    await runner.resolveApproval(state.pendingApprovalId, kind === "user_denied" ? "denied" : "approved");
  }
  const terminal = collected.filter(e => /^tool\.(completed|failed|denied)$/.test(e.type));
  expect(terminal.map(e => e.type)).toEqual([`tool.${status}`]);
  const payload = terminal[0]!.payload as { tool_call_id: string; result: Record<string, unknown> };
  const rows = sqlite.query("SELECT id, status, output_json FROM tool_calls WHERE run_id=?").all(state.id);
  expect(rows).toEqual([{ id: payload.tool_call_id, status, output_json: JSON.stringify(payload.result) }]);
  expect(state.observations.map(obs => obs.kind)).toEqual([kind]);
  for (const messages of [state.messages, messageRepository.getMessagesForRun(state.id)]) {
    const tools = messages.filter(m => m.role === "tool");
    expect(tools.map(m => m.toolStatus)).toEqual([status]);
    expect(tools[0]!.toolCallId).toBe(payload.tool_call_id);
  }
  expect(state.status).toBe("completed");
  return payload.result;
}

test("R3-7 nonzero exit is failed everywhere and retains both streams", async () => {
  const result = await checkOutcome("run echo output; echo problem >&2; exit 7", "failed", "tool_failed");
  expect(result["exitCode"]).toBe(7);
  expect(result["stdout"]).toContain("output");
  expect(result["stderr"]).toContain("problem");
});

test("R3-8 one terminal event for success, errors, timeout and user denial", async () => {
  await checkOutcome("run echo hello", "completed", "tool_result");
  await checkOutcome("read missing-r3.txt", "failed", "tool_failed");
  const slow = process.platform === "win32" ? "run Start-Sleep -Seconds 2" : "run sleep 2";
  const timeout = await checkOutcome(slow, "failed", "tool_failed", 60);
  expect(timeout["timedOut"]).toBe(true);
  await checkOutcome("run echo cancelled", "denied", "user_denied");
});

test("R3-8 a policy denial is distinct from user denial", async () => {
  const previous = getSecurityPolicy();
  try {
    setSecurityPolicy({ denylist: ["shell_run"] });
    await checkOutcome("run echo blocked", "denied", "tool_denied");
  } finally {
    setSecurityPolicy(previous);
  }
});
