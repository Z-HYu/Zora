import { afterEach, describe, expect, spyOn, test } from "bun:test";
import { contextBuilder } from "../src/agent/context/context-builder";
import { EventBus } from "../src/events/bus";
import { AgentRunner } from "../src/agent/runner";
import { RunStore } from "../src/agent/run/store";
import { classifyTaskHeuristic, parseModelRouteJson } from "../src/agent/routing/task-router";
import type { ZoraEvent } from "../src/events/protocol";
import { mergeCapability } from "../src/models/capability";
import { OpenAICompatibleBackend } from "../src/models/openai";
import { buildInferencePolicy, permitsTool } from "../src/models/policy";
import { modelRouter } from "../src/models/router";
import type { ModelBackend, ModelRequest, ModelStreamEvent } from "../src/models/types";
import { engageKillSwitch, resumeKillSwitch } from "../src/security/kill";
import { getSecurityPolicy, setSecurityPolicy } from "../src/security/policy";

const thinking = mergeCapability({ provider: "mock" });
const policyFor = (text: string) => buildInferencePolicy(classifyTaskHeuristic(text), thinking);
const imageEndpoint = {
  purpose: "image_generation" as const, modelId: "gemini-3-pro-image",
  name: "private-label", provider: "gemini", endpoint: "https://images.invalid/v1",
  apiKey: "secret-never-in-prompt"
};
const spies: { mockRestore(): void }[] = [];
afterEach(() => {
  while (spies.length) spies.pop()!.mockRestore();
});

describe("independent intent, thinking and tool scope", () => {
  test("capability questions never ask for execution, including with an existing skill", () => {
    for (const text of [
      "你能生成图片吗", "你可以帮我生成一张图片吗？", "可以生成图片吗", "你能做什么？", "你会截图吗？",
      "你可以执行终端命令吗", "你支持读取本地文件吗", "Can you generate images?"
    ]) {
      const route = classifyTaskHeuristic(text, { hasActiveSkill: true, hasObservations: true });
      expect(route.intent).toBe("capability_query");
      expect(route.needsModelRoute).toBeUndefined();
      expect(buildInferencePolicy(route, thinking)).toMatchObject({ thinking: "off", toolMode: "none" });
    }
  });

  test("one simple action can use one tool while a complex plan uses none", () => {
    for (const [text, name] of [
      ["截图", "screen.capture"], ["帮我读取 README.md", "file.read"],
      ["记住我喜欢中文", "memory.write"], ["当前目录有哪些文件", "shell.run"]
    ] as const) {
      const policy = policyFor(text);
      expect(policy).toMatchObject({ complexity: "simple", toolMode: "selective", thinking: "off" });
      expect(permitsTool(policy, name)).toBe(true);
      expect(permitsTool(policy, "file.write")).toBe(false);
    }
    expect(policyFor("帮我生成一张猫的图片")).toMatchObject({
      intent: "execution", toolNames: ["image.generate"], thinking: "off"
    });
    expect(policyFor("帮我设计数据库架构")).toMatchObject({
      complexity: "complex", intent: "planning", toolMode: "none", thinking: "on"
    });
    expect(policyFor("帮我分析并整理磁盘")).toMatchObject({ toolMode: "full", thinking: "on" });
    expect(policyFor("如何生成图片？").allowTools).toBe(false);
    expect(policyFor("帮我生成一份海报提示词").allowTools).toBe(false);
  });

  test("L2 complexity alone does not authorize execution", () => {
    expect(buildInferencePolicy("complex", thinking).allowTools).toBe(false);
    const route = parseModelRouteJson('{"complexity":"complex","reason":"untrusted"}')!;
    expect(buildInferencePolicy(route, thinking).allowTools).toBe(false);
    const plan = parseModelRouteJson('{"complexity":"complex","intent":"planning"}')!;
    expect(buildInferencePolicy(plan, thinking).toolMode).toBe("none");
    const action = parseModelRouteJson('{"complexity":"simple","intent":"execution"}')!;
    expect(buildInferencePolicy(action, thinking)).toMatchObject({ thinking: "off", allowTools: true });
    expect(parseModelRouteJson("complex")).toBeNull();
  });

  test("explicit thinking preference is bounded by the model's capabilities", () => {
    const plan = { intent: "information", complexity: "simple", thinking: "on" } as const;
    expect(buildInferencePolicy(plan, thinking).thinking).toBe("on");
    expect(buildInferencePolicy(plan, mergeCapability({ supportsThinking: false })).thinking).toBe("off");
    const policy = buildInferencePolicy(
      classifyTaskHeuristic("画一只猫"),
      mergeCapability({ supportsThinking: true, supportsDisableThinking: false })
    );
    expect(policy.promptSuppressThinking).toBe(true);
    expect(permitsTool(policy, "image.generate")).toBe(true);
  });
});

describe("runtime capability snapshot", () => {
  test("shared identity, live configuration and privacy without leaking credentials", () => {
    const image = spyOn(modelRouter, "getActiveImageEndpoint").mockReturnValue(null);
    spies.push(image);
    const state = new RunStore().create({ input: [], modelId: "mock-backend" });
    const ask = () => contextBuilder.buildSimple(state, policyFor("你能生成图片吗"));
    expect(ask().systemPrompt).toContain("image.generate=not_configured");
    image.mockReturnValue(imageEndpoint);
    expect(ask().systemPrompt).toContain("image.generate=blocked_by_privacy");
    state.privacyMode = "allow_cloud";
    const direct = ask();
    expect(direct.tools).toHaveLength(0);
    expect(direct.systemPrompt).toContain("image.generate=configured");
    expect(direct.systemPrompt).toContain("gemini-3-pro-image");
    expect(direct.systemPrompt).not.toContain("<<<tool_call>>>");
    expect(direct.systemPrompt).not.toContain("Available tools:");
    const exec = contextBuilder.build(state, policyFor("帮我生成一张海报"));
    expect(exec.tools.map((tool) => tool.name)).toEqual(["image.generate"]);
    expect(exec.systemPrompt).toContain("image.generate(prompt,");
    expect(exec.systemPrompt).not.toContain("shell.run(command");
    expect(exec.systemPrompt.split("Runtime:")[0]).toEqual(direct.systemPrompt.split("Runtime:")[0]);
    for (const ctx of [exec, direct]) {
      expect(ctx.systemPrompt).toContain("You are Zora");
      expect(ctx.systemPrompt).not.toContain(imageEndpoint.apiKey);
      expect(ctx.systemPrompt).not.toContain(imageEndpoint.endpoint);
      expect(ctx.systemPrompt).not.toContain(imageEndpoint.name);
    }
  });

  test("the tool directory follows remote approval rules and changes to local policy", () => {
    const prior = getSecurityPolicy();
    const state = new RunStore().create({ input: [], modelId: "mock-backend" });
    const build = () => contextBuilder.build(state, policyFor("写入 hello.txt"));
    try {
      setSecurityPolicy({ allowlist: null, denylist: [] });
      expect(build().systemPrompt).toContain("file.write=available");
      state.remote = true;
      expect(build().systemPrompt).toContain("file.write=requires_approval");
      expect(build().tools.map((tool) => tool.name)).toEqual(["file.write"]);
      setSecurityPolicy({ denylist: ["file.write"] });
      expect(build().systemPrompt).toContain("file.write=blocked_by_policy");
      expect(build().tools).toHaveLength(0);
      expect(build().systemPrompt).not.toContain("<<<tool_call>>>");
    } finally {
      setSecurityPolicy(prior);
    }
  });

  test("a paused runtime keeps capability awareness and removes executable definitions", () => {
    const state = new RunStore().create({ input: [], modelId: "mock-backend" });
    try {
      engageKillSwitch("test");
      const ctx = contextBuilder.build(state, policyFor("帮我分析并整理磁盘"));
      expect(ctx.systemPrompt).toContain("file.read=paused");
      expect(ctx.systemPrompt).not.toContain("Available tools:");
      expect(ctx.tools).toHaveLength(0);
    } finally {
      resumeKillSwitch();
    }
  });
});

function scriptedRunner(...responses: ModelStreamEvent[]) {
  const requests: ModelRequest[] = [];
  const events = new EventBus();
  const seen: ZoraEvent[] = [];
  events.subscribe((event) => { seen.push(event); });
  const backend: ModelBackend = {
    type: "mock", id: "mock-backend", name: "mock",
    async *generateStream(request) {
      requests.push(request);
      const response = responses.shift();
      if (!response) throw new Error("Unexpected extra inference");
      yield response;
    }
  };
  spies.push(spyOn(modelRouter, "getBackend").mockReturnValue(backend));
  const runner = new AgentRunner({ events });
  const send = async (text: string, threadId?: string) => {
    const state = runner.createRun({ input: [{ type: "text", text }], threadId, modelId: backend.id });
    await runner.startRun(state.id);
    return state;
  };
  return { runner, seen, send, requests };
}

describe("runner enforces turn scope", () => {
  test("DeepSeek request carries the configured image capability without granting tools", async () => {
    const backend = new OpenAICompatibleBackend(
      "chat-id", "DeepSeek", "https://chat.invalid/v1", "test-chat-secret", "deepseek-v4-flash", "deepseek"
    );
    spies.push(
      spyOn(modelRouter, "getBackend").mockReturnValue(backend),
      spyOn(modelRouter, "getActiveImageEndpoint").mockReturnValue(imageEndpoint),
      spyOn(modelRouter, "getCapability").mockReturnValue(mergeCapability({
        provider: "deepseek", supportsThinking: true, supportsDisableThinking: false
      }))
    );
    const bodies: ModelRequest[] = [];
    const originalFetch = globalThis.fetch;
    try {
      globalThis.fetch = (async (_url: unknown, init?: RequestInit) => {
        bodies.push(JSON.parse(String(init?.body)));
        return new Response('data: {"choices":[{"delta":{"content":"ok"}}]}\n\ndata: [DONE]\n\n');
      }) as typeof fetch;
      const runner = new AgentRunner({ events: new EventBus() });
      const state = runner.createRun({
        input: [{ type: "text", text: "你能生成图片吗" }], privacyMode: "allow_cloud"
      });
      await runner.startRun(state.id);
      expect(state.status).toBe("completed");
      expect(bodies).toHaveLength(1);
      expect(bodies[0]!.model).toBe("deepseek-v4-flash");
      const system = bodies[0]!.messages.filter((m) => m.role === "system");
      expect(system).toHaveLength(1);
      const prompt = system[0]!.content;
      expect(prompt).toContain("chat=deepseek-v4-flash");
      expect(prompt).toContain("image=gemini-3-pro-image");
      expect(prompt).toContain("image.generate=configured");
      expect(prompt).toContain("Intent: capability_query");
      expect(prompt).not.toContain("<<<tool_call>>>");
      expect(prompt).not.toContain("test-chat-secret");
      expect(prompt).not.toContain(imageEndpoint.apiKey);
    } finally {
      globalThis.fetch = originalFetch;
    }
  });

  test("the built-in mock distinguishes the original question from an image request", async () => {
    const runner = new AgentRunner({ events: new EventBus() });
    const state = runner.createRun({
      modelId: "mock-backend", input: [{ type: "text", text: "你能生成图片吗" }]
    });
    await runner.startRun(state.id);
    expect(state.status).toBe("completed");
    expect(state.counters.modelCalls).toBe(1);
    expect(state.counters.toolCalls).toBe(0);
  });

  test("structured calls and text markers cannot override a question or a selected tool", async () => {
    const { send, seen } = scriptedRunner(
      { done: true, toolCall: { name: "image.generate", arguments: { prompt: "cat" } } },
      { done: true, text: '<<<tool_call>>>{"name":"shell.run","input":{"command":"echo nope"}}<<<end>>>' }
    );
    for (const text of ["你能生成图片吗", "读取 README.md"]) {
      const state = await send(text);
      expect(state.status).toBe("failed");
      expect(state.error).toContain("permitted scope");
      expect(state.counters.toolCalls).toBe(0);
      expect(state.pendingApprovalId).toBeUndefined();
    }
    expect(seen.some((event) => event.type.startsWith("tool."))).toBe(false);
  });

  test("after a tool result the same turn stays narrow and a follow-up gets a fresh route", async () => {
    const { send, requests, seen } = scriptedRunner(
      { done: true, toolCall: { name: "file.read", arguments: { path: "not-present.txt" } } },
      { done: true, text: "文件不存在。" }, { done: true, text: "可以配置图片生成模型。" }
    );
    const state = await send("读取 not-present.txt");
    expect(state.status).toBe("completed");
    expect(state.observations).toHaveLength(1);
    expect((await send("你能生成图片吗", state.threadId)).status).toBe("completed");
    expect(requests.map((r) => r.policy?.toolNames)).toEqual([["file.read"], ["file.read"], []]);
    expect(requests[2]?.policy?.intent).toBe("capability_query");
    expect(seen.filter((e) => e.type === "step.finished" &&
      (e.payload as { step_name?: string }).step_name === "task_route")).toHaveLength(2);
  });

  test("approval and resume cannot turn a single-tool request into full execution", async () => {
    const { runner, send, requests } = scriptedRunner(
      { done: true, toolCall: { name: "shell.run", arguments: { command: "echo example" } } },
      { done: true, toolCall: { name: "file.read", arguments: { path: "unrelated.txt" } } }
    );
    const state = await send("run echo example");
    expect(state.status).toBe("waiting_for_approval");
    await runner.resolveApproval(state.pendingApprovalId!, "denied");
    expect(requests[1]?.policy?.toolNames).toEqual(["shell.run"]);
    expect(state.counters.toolCalls).toBe(1);
    expect(state.error).toContain("permitted scope");
  });
});
