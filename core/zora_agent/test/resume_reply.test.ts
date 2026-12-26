import { expect, spyOn, test } from "bun:test";
import { EventBus } from "../src/agent/events";
import { contextBuilder } from "../src/agent/context";
import { collectModelResult } from "../src/agent/output_parser";
import { AgentRunner } from "../src/agent/runner";
import { runStore, threadStore } from "../src/agent/store";
import { eventRepository, messageRepository, runRepository } from "../src/database/repository";
import { modelRouter } from "../src/models/router";
import type { ModelBackend, ModelMessage } from "../src/models/types";

const prefix = "def greet(name):\n    return ";
const middle = "'Hello, '";
const ending = " + name";

test("resume reserves the exact ending without moving assistant text into system or history", () => {
  const state = runStore.create({ input: [{ type: "text", text: "Write a story" }] });
  try {
    const long = "Paragraph. ".repeat(5000) + "the last line  ";
    const ctx = contextBuilder.build(state, undefined, {
      contextWindow: 4096, enableMemoryRecall: false, replyPrefix: long
    });
    expect(ctx.messages.at(-2)?.role).toBe("assistant");
    expect(String(ctx.messages.at(-2)?.content).endsWith("the last line  ")).toBeTrue();
    expect(ctx.messages.at(-1)?.role).toBe("user");
    expect(ctx.messages.at(-1)?.content).toContain("Continue");
    expect(ctx.systemPrompt).not.toContain("the last line");
    expect(ctx.budget.estimatedTokens).toBeLessThanOrEqual(4096 - 512);
    expect(state.messages.map(m => m.content)).toEqual(["Write a story"]);
    const backend = modelRouter.getBackend("mock-backend");
    const native = contextBuilder.build(state, undefined, { backend, replyPrefix: prefix });
    expect(native.messages.at(-1)).toEqual({ role: "assistant", content: prefix });

    state.messages[0]!.attachments = [{ kind: "image", name: "story.png", uri: "data:image/png;base64,AA==" }];
    const withImage = contextBuilder.build(state, undefined, {
      contextWindow: 4096, enableMemoryRecall: false, replyPrefix: long
    });
    expect(withImage.messages.some(m => Array.isArray(m.content) && m.content.some(p => p.type === "image_url")))
      .toBeTrue();
    expect(String(withImage.messages.at(-2)?.content).endsWith("the last line  ")).toBeTrue();
    expect(withImage.budget.estimatedTokens).toBeLessThanOrEqual(4096 - 512);
  } finally {
    runStore.deleteThread(state.threadId);
    threadStore.delete(state.threadId);
  }
});

test("a continuation preserves code fences and a new sentence sharing the same start", async () => {
  const visible = 'Example:\n```text\n';
  const extra = 'Example: here\n<<<tool_call>>>{"name":"file.read","input":{}}<<<end>>>\n```';
  async function* stream() {
    yield { text: "Example:", done: false };
    yield { text: extra.slice(8), done: true };
  }
  const output: string[] = [];
  const result = await collectModelResult(stream(), {
    runId: "r", replyPrefix: visible, echoPrefix: visible, onDelta: (_, delta) => { output.push(delta); }
  });
  expect(result.type).toBe("final");
  expect(output.join("")).toBe(extra);
});

test("a partial prefix match before a structured tool call remains visible", async () => {
  const visible = "Step 1. ";
  async function* stream() {
    yield { text: "Step", done: false };
    yield { toolCall: { name: "file.read", arguments: {} }, done: true };
  }
  const output: string[] = [];
  const result = await collectModelResult(stream(), {
    runId: "r", replyPrefix: visible, echoPrefix: visible, onDelta: (_, delta) => { output.push(delta); }
  });
  expect(result).toMatchObject({ type: "tool_call", text: visible + "Step" });
  expect(output.join("")).toBe("Step");
});

function requestText(messages: ModelMessage[]) {
  return messages.map(({ content }) => typeof content === "string" ? content :
    content.map(part => part.type === "text" ? part.text : "").join("")).join("\n");
}

function restart(runId: string, events: EventBus) {
  const active = runRepository.getActiveRuns().filter(row => row.id === runId);
  const spy = spyOn(runRepository, "getActiveRuns").mockReturnValue(active);
  try {
    runStore.delete(runId);
    const runner = new AgentRunner({ events });
    runner.recoverInterruptedRuns();
    return runner;
  } finally {
    spy.mockRestore();
  }
}

test("restarting a paused model reply keeps its route and tool scope", async () => {
  const events = new EventBus();
  let runner = new AgentRunner({ events });
  const calls: string[] = [];
  const backend: ModelBackend = {
    id: "scripted", name: "scripted", type: "openai-compatible",
    async *generateStream(request) {
      if (request.temperature === 0) {
        calls.push("classify");
        yield { text: '{"intent":"planning","complexity":"complex"}', done: true };
      } else {
        calls.push(`${request.policy?.intent}:${request.policy?.toolMode}`);
        yield { text: calls.length === 2 ? prefix : ending, done: true };
      }
    }
  };
  const spy = spyOn(modelRouter, "getBackend").mockReturnValue(backend);
  const state = runner.createRun({
    input: [{ type: "text", text: "Tell me a detailed story about writing a greeting function." }],
    modelId: backend.id, privacyMode: "allow_cloud"
  });
  events.subscribe(async event => {
    if (event.type === "message.delta" && event.payload.delta === prefix) await runner.pauseRun(state.id);
  });
  try {
    await runner.startRun(state.id);
    expect(state.status).toBe("paused");
    runner = restart(state.id, events);
    await runner.resumeRun(state.id);
    expect(calls).toEqual(["classify", "planning:none", "planning:none"]);
    expect(runner.getRun(state.id)?.messages.at(-1)?.content).toBe(prefix + ending);
  } finally {
    spy.mockRestore();
    runner.deleteThread(state.threadId);
  }
});

test("resuming before the first token reuses the open assistant message", async () => {
  const events = new EventBus();
  const runner = new AgentRunner({ events });
  const state = runner.createRun({
    modelId: "mock-backend", input: [{ type: "text", text: "Tell me a short story" }]
  });
  const starts: string[] = [];
  events.subscribe(async event => {
    if (event.type !== "message.started" || event.payload.role !== "assistant") return;
    starts.push(event.payload.message_id);
    if (starts.length === 1) await runner.pauseRun(state.id);
  });
  try {
    await runner.startRun(state.id);
    expect(state.status).toBe("paused");
    await runner.resumeRun(state.id);
    expect(state.status).toBe("completed");
    expect(starts).toHaveLength(1);
    const rows = messageRepository.getMessagesForRun(state.id);
    expect(rows.map(row => row.role)).toEqual(["user", "assistant"]);
    expect(rows[1]!.id).toBe(starts[0]!);
    expect(rows[1]!.content).not.toBeEmpty();
  } finally {
    runner.deleteThread(state.threadId);
  }
});

test("a late chunk from the aborted request cannot enter a live continuation", async () => {
  const events = new EventBus();
  const runner = new AgentRunner({ events });
  const resumed = Promise.withResolvers<void>();
  const release = Promise.withResolvers<void>();
  const backend: ModelBackend = {
    id: "mock-backend", name: "mock", type: "mock", supportsAssistantPrefill: true,
    async *generateStream(request) {
      if (request.messages.at(-1)?.role === "assistant") {
        resumed.resolve();
        await release.promise;
        yield { text: ending, done: true };
      } else {
        yield { text: prefix, done: false };
        await resumed.promise;
        yield { text: "late text", reasoning: "late reasoning", done: true };
      }
    }
  };
  const spy = spyOn(modelRouter, "getBackend").mockReturnValue(backend);
  const state = runner.createRun({ input: [{ type: "text", text: "你好" }], modelId: backend.id });
  let continuation: ReturnType<AgentRunner["resumeRun"]> | undefined;
  events.subscribe(async event => {
    if (event.type === "message.delta" && event.payload.delta === prefix) {
      await runner.pauseRun(state.id);
      continuation = runner.resumeRun(state.id);
    }
  });
  try {
    await runner.startRun(state.id);
    expect(state.status).toBe("running");
    expect(eventRepository.getOpenAssistantReply(state.id)?.text).toBe(prefix);
    release.resolve();
    await continuation;
    expect(state.status).toBe("completed");
    expect(state.messages.at(-1)?.content).toBe(prefix + ending);
    expect(eventRepository.getEventsForRun(state.id).some(e => e.type === "reasoning.message.delta")).toBeFalse();
  } finally {
    release.resolve();
    spy.mockRestore();
    runner.deleteThread(state.threadId);
  }
});

test("a tool call ends the resumed message and the tool result starts a fresh answer", async () => {
  const events = new EventBus();
  const runner = new AgentRunner({ events });
  const requests: ModelMessage[][] = [];
  const backend: ModelBackend = {
    id: "mock-backend", name: "mock", type: "mock",
    async *generateStream(request) {
      requests.push(request.messages);
      if (requests.length === 1) yield { text: "Checking…", done: true };
      else if (requests.length === 2) {
        yield { toolCall: { name: "file.read", arguments: { path: "missing.txt" } }, done: true };
      } else yield { text: "File unavailable.", done: true };
    }
  };
  const spy = spyOn(modelRouter, "getBackend").mockReturnValue(backend);
  const state = runner.createRun({ input: [{ type: "text", text: "read missing.txt" }], modelId: backend.id });
  events.subscribe(async event => {
    if (event.type === "message.delta" && event.payload.delta === "Checking…") await runner.pauseRun(state.id);
  });
  try {
    await runner.startRun(state.id);
    expect(state.status).toBe("paused");
    const open = eventRepository.getOpenAssistantReply(state.id);
    await runner.resumeRun(state.id);
    expect(state.status).toBe("completed");
    expect(state.messages.map(message => message.role)).toEqual(["user", "assistant", "tool", "assistant"]);
    expect(state.messages[1]).toMatchObject({ id: open?.id, content: "Checking…", toolName: "file.read" });
    expect(state.messages[3]?.id).not.toBe(open?.id);
    expect(requests).toHaveLength(3);
    expect(requestText(requests[2]!)).not.toContain("Continue the unfinished");
    expect(requestText(requests[2]!).split("Checking…")).toHaveLength(2);
  } finally {
    spy.mockRestore();
    runner.deleteThread(state.threadId);
  }
});

for (const scenario of ["resume twice", "restart while paused", "stop after resuming"]) {
  test(`one assistant message survives streaming pause: ${scenario}`, async () => {
    const events = new EventBus();
    let runner = new AgentRunner({ events });
    const requests: ModelMessage[][] = [];
    const backend: ModelBackend = {
      id: "mock-backend", name: "mock", type: "mock",
      async *generateStream(request) {
        requests.push(request.messages);
        // The second request echoes the old text across several chunks.
        const chunks = [
          [prefix, "stale first request"],
          [prefix.slice(0, 5), prefix.slice(5, -3), prefix.slice(-3) + middle, "stale second request"],
          [ending],
          ["OK"]
        ][requests.length - 1]!;
        for (const text of chunks) yield { text, done: false };
        yield { done: true };
      }
    };
    const backendSpy = spyOn(modelRouter, "getBackend").mockReturnValue(backend);
    const state = runner.createRun({
      modelId: backend.id, input: [{ type: "text", text: "写一个 Python 问候函数" }]
    });
    const { id, threadId } = state;
    const stop = scenario === "stop after resuming";
    const frames: { type: string; messageId: string; delta?: string }[] = [];
    events.subscribe(async event => {
      if (event.run_id !== id || event.payload?.role !== "assistant" || !event.type.startsWith("message.")) return;
      const frame = { type: event.type, messageId: event.payload.message_id, delta: event.payload.delta };
      frames.push(frame);
      if (event.type !== "message.delta") return;
      if (requests.length === 1 || (requests.length === 2 && frame.delta.endsWith(middle))) {
        if (stop && requests.length === 2) await runner.cancelRun(id);
        else await runner.pauseRun(id);
      }
    });

    try {
      await runner.startRun(id);
      expect(state.status).toBe("paused");
      const messageId = frames[0]!.messageId;
      expect(eventRepository.getOpenAssistantReply(id)).toEqual({ id: messageId, text: prefix });
      if (scenario === "restart while paused") runner = restart(id, events);
      expect(runner.getRun(id)?.status).toBe("paused");
      await runner.resumeRun(id);
      expect(runner.getRun(id)?.status).toBe(stop ? "cancelled" : "paused");
      expect(requestText(requests[1]!).split(prefix)).toHaveLength(2);
      if (!stop) {
        await runner.resumeRun(id);
        expect(runner.getRun(id)?.status).toBe("completed");
        expect(requestText(requests[2]!).split(prefix + middle)).toHaveLength(2);
      }
      const expected = prefix + middle + (stop ? "" : ending);
      expect(frames.filter(frame => frame.type === "message.started")).toHaveLength(1);
      expect(frames.filter(frame => frame.type === "message.completed")).toHaveLength(stop ? 0 : 1);
      expect(frames.every(frame => frame.messageId === messageId)).toBeTrue();
      expect(frames.map(frame => frame.delta).join("")).toBe(expected);
      const rows = messageRepository.getMessagesForRun(id).filter(row => row.role === "assistant");
      expect(rows).toHaveLength(1);
      expect(rows[0]).toMatchObject({ id: messageId, content: expected });
      expect(rows[0]!.status).toBe(stop ? "interrupted" : undefined);
      const page = threadStore.messages(threadId);
      expect(page.messages.map(row => row.role)).toEqual(["user", "assistant"]);
      expect(page.messages[1]!.id).toBe(messageId);
      expect(JSON.parse(page.messages[1]!.contentJson).text).toBe(expected);

      const next = runner.createRun({ threadId, modelId: backend.id, input: [{ type: "text", text: "解释这段函数" }] });
      await runner.startRun(next.id);
      expect(next.status).toBe("completed");
      expect(requests.at(-1)!.filter(message => message.role === "assistant"))
        .toEqual([{ role: "assistant", content: expected }]);
    } finally {
      backendSpy.mockRestore();
      runner.deleteThread(threadId);
    }
  });
}
