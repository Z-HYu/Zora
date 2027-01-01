import { expect, spyOn, test } from "bun:test";
import { EventBus } from "../src/events/bus";
import { collectModelResult } from "../src/agent/inference/output-parser";
import { AgentRunner } from "../src/agent/runner";
import { modelRouter } from "../src/models/router";
import type { ModelBackend } from "../src/models/types";

const envelope = '<<<tool_call>>>\n{"name":"file_read","input":{"path":"missing.txt"}}\n<<<end>>>';

async function collect(chunks: string[]) {
  const deltas: string[] = [];
  async function* stream() {
    for (const text of chunks) yield { text, done: false };
  }
  const result = await collectModelResult(stream(), {
    runId: "r",
    onDelta: (_, text) => { deltas.push(text); }
  });
  return { result, visible: deltas.join("") };
}

test("a tool marker split at any byte stays out of public text", async () => {
  for (let i = 0; i <= envelope.length; i++) {
    const { result, visible } = await collect([envelope.slice(0, i), envelope.slice(i)]);
    expect(result.type).toBe("tool_call");
    expect(visible).toBe("");
  }
  const { result, visible } = await collect([..."Checking…\n" + envelope]);
  expect(visible).toBe("Checking…\n");
  expect(result).toMatchObject({ type: 'tool_call', toolCalls: [{ toolName: 'file_read' }] });
});

test("code examples, comparisons and malformed markers stay literal", async () => {
  for (const text of [
    "2 < 3 and 5 > 4", "a <<<tool_", "<<<tool_call>>>not JSON<<<end>>>",
    "```text\n" + envelope + "\n```", "~~~text\n" + envelope + "\n~~~",
    "`" + envelope + "`", "`example: " + envelope + "`"
  ]) {
    const { result, visible } = await collect([...text]);
    expect(result.type).toBe("final");
    expect(visible).toBe(text);
  }
});

test("the runner emits one tool event sequence without an extra Calling tool message", async () => {
  const events = new EventBus();
  const visible: string[] = [];
  const requested: string[] = [];
  events.subscribe((event) => {
    if (event.type === "message.delta") {
      const { role, delta } = event.payload as { role: string; delta: string };
      if (role === "assistant") visible.push(delta);
    }
    if (event.type === "tool.requested") {
      requested.push((event.payload as { tool_name: string }).tool_name);
    }
  });
  let turn = 0;
  const backend: ModelBackend = {
    id: "mock-backend", name: "mock", type: "mock",
    async *generateStream() {
      if (turn++ === 0) {
        for (const text of envelope) yield { text, done: false };
      } else {
        yield { text: "文件不存在。", done: true };
      }
    }
  };
  const backendSpy = spyOn(modelRouter, "getBackend").mockReturnValue(backend);
  try {
    const runner = new AgentRunner({ events });
    const state = runner.createRun({
      modelId: backend.id, input: [{ type: "text", text: "read missing.txt" }]
    });
    await runner.startRun(state.id);
    expect(state.status).toBe("completed");
    expect(requested).toEqual(["file_read"]);
    expect(visible.join("")).toBe("文件不存在。");
    expect(state.messages.some((m) => m.role === "tool")).toBe(true);
  } finally {
    backendSpy.mockRestore();
  }
});
