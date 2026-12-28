import { afterEach, describe, expect, spyOn, test } from "bun:test";
import { contextBuilder } from "../src/agent/context/context-builder";
import { EventBus } from "../src/events/bus";
import { AgentRunner } from "../src/agent/runner";
import { RunStore } from "../src/agent/run/store";
import { parseModelRoute } from "../src/agent/routing/task-router";
import type { ZoraEvent } from "../src/events/protocol";
import { mergeCapability } from "../src/models/capability";
import { OpenAICompatibleBackend } from "../src/models/openai";
import { buildInferencePolicy, permitsTool } from "../src/models/policy";
import { modelRouter } from "../src/models/router";
import type { ModelBackend, ModelRequest, ModelStreamEvent } from "../src/models/types";
import { engageKillSwitch, resumeKillSwitch } from "../src/security/kill";
import { getSecurityPolicy, setSecurityPolicy } from "../src/security/policy";

const thinking = mergeCapability({ provider: "mock" });
const policyFor = (tool: string) => buildInferencePolicy(
  parseModelRoute({ intent: "execution", complexity: "simple", tool })!, thinking
);
const capabilityQuery = { intent: "capability_query", complexity: "simple" } as const;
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
  test("non-execution intents have no tool scope regardless of complexity", () => {
    for (const intent of ["conversation", "information", "capability_query", "planning"]) {
      for (const complexity of ["simple", "complex"]) {
        const route = parseModelRoute({ intent, complexity })!;
        expect(buildInferencePolicy(route, thinking)).toMatchObject({ allowTools: false, toolMode: "none" });
      }
    }
    expect(buildInferencePolicy("complex", thinking).allowTools).toBe(false);
  });

  test("a single action stays narrow while an explicit multi-step plan can use multiple tools", () => {
    for (const name of ["screen_capture", "file_read", "memory_write", "shell_run", "image_generate"]) {
      const policy = policyFor(name);
      expect(policy).toMatchObject({ complexity: "simple", toolMode: "selective", thinking: "off" });
      expect(permitsTool(policy, name)).toBe(true);
      expect(permitsTool(policy, "file_write")).toBe(false);
    }
    const route = parseModelRoute({ intent: "execution", complexity: "complex", tools: ["file_read", "file_write"] })!;
    const policy = buildInferencePolicy(route, thinking);
    expect(policy).toMatchObject({ toolMode: "selective", thinking: "on" });
    expect(policy.toolNames).toEqual(["file_read", "file_write"]);
    expect(permitsTool(policy, "shell_run")).toBe(false);
  });

  test("explicit thinking preference is bounded by the model's capabilities", () => {
    const plan = { intent: "information", complexity: "simple", thinking: "on" } as const;
    expect(buildInferencePolicy(plan, thinking).thinking).toBe("on");
    expect(buildInferencePolicy(plan, mergeCapability({ supportsThinking: false })).thinking).toBe("off");
    const policy = buildInferencePolicy(
      parseModelRoute({ intent: "execution", complexity: "simple", tool: "image_generate" })!,
      mergeCapability({ supportsThinking: true, supportsDisableThinking: false })
    );
    expect(policy.promptSuppressThinking).toBe(true);
    expect(permitsTool(policy, "image_generate")).toBe(true);
  });
});

describe("runtime capability snapshot", () => {
  test("shared identity, live configuration and privacy without leaking credentials", () => {
    const image = spyOn(modelRouter, "getActiveImageEndpoint").mockReturnValue(null);
    spies.push(image);
    const state = new RunStore().create({ input: [], modelId: "mock-backend" });
    const ask = () => contextBuilder.buildSimple(state, buildInferencePolicy(capabilityQuery, thinking));
    expect(ask().systemPrompt).toContain("image_generate=not_configured");
    image.mockReturnValue(imageEndpoint);
    expect(ask().systemPrompt).toContain("image_generate=blocked_by_privacy");
    state.privacyMode = "allow_cloud";
    const direct = ask();
    expect(direct.tools).toHaveLength(0);
    expect(direct.toolCalling).toEqual({ protocol: 'none', tools: [] });
    expect(direct.systemPrompt).toContain("image_generate=configured");
    expect(direct.systemPrompt).toContain("gemini-3-pro-image");
    expect(direct.systemPrompt).not.toContain("<<<tool_call>>>");
    expect(direct.systemPrompt).not.toContain("Available tools:");
    const exec = contextBuilder.build(state, policyFor("image_generate"));
    expect(exec.tools.map((tool) => tool.name)).toEqual(["image_generate"]);
    expect(exec.toolCalling).toEqual({ protocol: 'prompt', tools: exec.tools });
    expect(exec.systemPrompt).toContain("image_generate(prompt,");
    expect(exec.systemPrompt).not.toContain("shell_run(command");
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
    const build = () => contextBuilder.build(state, policyFor("file_write"));
    try {
      setSecurityPolicy({ allowlist: null, denylist: [] });
      expect(build().systemPrompt).toContain("file_write=available");
      state.remote = true;
      expect(build().systemPrompt).toContain("file_write=requires_approval");
      expect(build().tools.map((tool) => tool.name)).toEqual(["file_write"]);
      setSecurityPolicy({ denylist: ["file_write"] });
      expect(build().systemPrompt).toContain("file_write=blocked_by_policy");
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
      const ctx = contextBuilder.build(state, policyFor("file_read"));
      expect(ctx.systemPrompt).toContain("file_read=paused");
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
    type: "openai-compatible", id: "scripted", name: "scripted",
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
    const state = runner.createRun({ input: [{ type: "text", text }], threadId, modelId: backend.id, privacyMode: "allow_cloud" });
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
        const content = bodies.length === 1 ? JSON.stringify(capabilityQuery) : "ok";
        return new Response("data: " + JSON.stringify({ choices: [{ delta: { content } }] }) + "\n\ndata: [DONE]\n\n");
      }) as typeof fetch;
      const runner = new AgentRunner({ events: new EventBus() });
      const state = runner.createRun({
        input: [{ type: "text", text: "你能生成图片吗" }], privacyMode: "allow_cloud"
      });
      await runner.startRun(state.id);
      expect(state.status).toBe("completed");
      expect(bodies).toHaveLength(2);
      expect(bodies[0]!.model).toBe("deepseek-v4-flash");
      const system = bodies[1]!.messages.filter((m) => m.role === "system");
      expect(system).toHaveLength(1);
      const prompt = system[0]!.content;
      expect(prompt).toContain("chat=deepseek-v4-flash");
      expect(prompt).toContain("image=gemini-3-pro-image");
      expect(prompt).toContain("image_generate=configured");
      expect(prompt).toContain("Intent: capability_query");
      expect(prompt).not.toContain("<<<tool_call>>>");
      expect(prompt).not.toContain("test-chat-secret");
      expect(prompt).not.toContain(imageEndpoint.apiKey);
    } finally {
      globalThis.fetch = originalFetch;
    }
  });

  test("the built-in mock does not act on a natural language image question", async () => {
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
      { done: true, text: JSON.stringify(capabilityQuery) },
      { done: true, toolCall: { name: "image_generate", arguments: { prompt: "cat" } } },
      { done: true, text: JSON.stringify({ intent: "execution", complexity: "simple", tool: "file_read" }) },
      { done: true, text: '<<<tool_call>>>{"name":"shell_run","input":{"command":"echo nope"}}<<<end>>>' }
    );
    for (const text of ["你能生成图片吗", "读取 README.md"]) {
      const state = await send(text);
      expect(state.status).toBe("failed");
      expect(state.error).toContain("工具调用超出本轮允许的范围");
      expect(state.counters.toolCalls).toBe(0);
      expect(state.pendingApprovalId).toBeUndefined();
    }
    expect(seen.some((event) => event.type.startsWith("tool."))).toBe(false);
  });

  test("after a tool result the same turn stays narrow and a follow-up gets a fresh route", async () => {
    const { send, requests, seen } = scriptedRunner(
      { done: true, text: JSON.stringify({ intent: "execution", complexity: "simple", tool: "file_read" }) },
      { done: true, toolCall: { name: "file_read", arguments: { path: "not-present.txt" } } },
      { done: true, text: "文件不存在。" }, { done: true, text: JSON.stringify(capabilityQuery) },
      { done: true, text: "可以配置图片生成模型。" }
    );
    const state = await send("读取 not-present.txt");
    expect(state.status).toBe("completed");
    expect(state.observations).toHaveLength(1);
    expect((await send("你能生成图片吗", state.threadId)).status).toBe("completed");
    expect(requests.map((r) => r.policy?.toolNames)).toEqual([[], ["file_read"], ["file_read"], [], []]);
    expect(requests[4]?.policy?.intent).toBe("capability_query");
    expect(seen.filter((e) => e.type === "step.finished" &&
      (e.payload as { step_name?: string }).step_name === "task_route")).toHaveLength(2);
  });

  test("approval and resume cannot turn a single-tool request into full execution", async () => {
    const { runner, send, requests } = scriptedRunner(
      { done: true, text: JSON.stringify({ intent: "execution", complexity: "complex", tool: "shell_run" }) },
      { done: true, toolCall: { name: "shell_run", arguments: { command: "echo example" } } },
      { done: true, toolCall: { name: "file_read", arguments: { path: "unrelated.txt" } } }
    );
    const state = await send("run echo example");
    expect(state.status).toBe("waiting_for_approval");
    await runner.resolveApproval(state.pendingApprovalId!, "denied");
    expect(requests).toHaveLength(3);
    expect(requests[2]?.policy?.toolNames).toEqual(["shell_run"]);
    expect(state.counters.toolCalls).toBe(1);
    expect(state.error).toContain("工具调用超出本轮允许的范围");
  });
});
