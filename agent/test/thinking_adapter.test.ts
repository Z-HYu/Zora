import { describe, expect, test } from "bun:test";
import { applyThinkingToRequestBody } from "../src/models/adapters/thinking";
import { mergeCapability } from "../src/models/capability";
import { parseModelRoute } from "../src/agent/routing/task-router";

describe("thinking adapter R4", () => {
  test("openai off sets reasoning_effort none", () => {
    const body: Record<string, unknown> = { model: "gpt-5.1" };
    applyThinkingToRequestBody({
      body,
      style: "openai_chat",
      provider: "openai",
      thinking: "off",
      capability: mergeCapability({
        provider: "openai",
        supportsDisableThinking: true,
        thinkingOffValue: "none"
      })
    });
    expect(body["reasoning_effort"]).toBe("none");
  });

  test("anthropic on enables thinking block", () => {
    const body: Record<string, unknown> = { model: "claude" };
    applyThinkingToRequestBody({
      body,
      style: "anthropic_messages",
      provider: "anthropic",
      thinking: "on",
      capability: mergeCapability({
        provider: "anthropic",
        supportsThinking: true
      })
    });
    expect((body["thinking"] as { type: string }).type).toBe("enabled");
  });

  test("anthropic off omits thinking", () => {
    const body: Record<string, unknown> = {
      thinking: { type: "enabled", budget_tokens: 100 }
    };
    applyThinkingToRequestBody({
      body,
      style: "anthropic_messages",
      provider: "anthropic",
      thinking: "off",
      capability: mergeCapability({ provider: "anthropic" })
    });
    expect(body["thinking"]).toBeUndefined();
  });

  test("deepseek off uses the native thinking control", () => {
    const body: Record<string, unknown> = {};
    applyThinkingToRequestBody({
      body,
      style: "openai_chat",
      provider: "deepseek",
      thinking: "off",
      capability: mergeCapability({ provider: "deepseek" })
    });
    expect(body).toEqual({ thinking: { type: "disabled" } });
  });

  test("qwen on sets enable_thinking true", () => {
    const body: Record<string, unknown> = {};
    applyThinkingToRequestBody({
      body,
      style: "openai_chat",
      provider: "qwen",
      thinking: "on",
      capability: mergeCapability({ provider: "qwen", supportsThinking: true })
    });
    expect(body["enable_thinking"]).toBe(true);
  });

  test("zhipu off uses thinking.disabled", () => {
    const body: Record<string, unknown> = {};
    applyThinkingToRequestBody({
      body,
      style: "openai_chat",
      provider: "zhipu",
      thinking: "off",
      capability: mergeCapability({ provider: "zhipu" })
    });
    expect((body["thinking"] as { type: string }).type).toBe("disabled");
  });

  test("ollama think flag", () => {
    const body: Record<string, unknown> = {};
    applyThinkingToRequestBody({
      body,
      style: "openai_chat",
      provider: "ollama",
      thinking: "on",
      capability: mergeCapability({ provider: "ollama" })
    });
    expect(body["think"]).toBe(true);
  });

  test("gemini never sends enable_thinking or reasoning_effort", () => {
    const body: Record<string, unknown> = { model: "gemini-2.5-flash" };
    applyThinkingToRequestBody({
      body,
      style: "openai_chat",
      provider: "gemini",
      thinking: "off",
      capability: mergeCapability({ provider: "gemini" }),
      endpoint: "https://generativelanguage.googleapis.com/v1beta/openai"
    });
    expect(body["enable_thinking"]).toBeUndefined();
    expect(body["reasoning_effort"]).toBeUndefined();
  });

  test("openai_compatible without control does not inject enable_thinking", () => {
    const body: Record<string, unknown> = {};
    applyThinkingToRequestBody({
      body,
      style: "openai_chat",
      provider: "openai_compatible",
      thinking: "off",
      capability: mergeCapability({
        provider: "openai_compatible",
        thinkingControl: "none"
      }),
      endpoint: "https://generativelanguage.googleapis.com/v1beta/openai"
    });
    expect(body["enable_thinking"]).toBeUndefined();
  });

  test("endpoint host infers gemini even if provider wrong", () => {
    const body: Record<string, unknown> = {};
    applyThinkingToRequestBody({
      body,
      style: "openai_chat",
      provider: "openai_compatible",
      thinking: "off",
      capability: mergeCapability({
        provider: "openai_compatible",
        thinkingControl: "custom",
        thinkingOffValue: "enable_thinking=false"
      }),
      endpoint: "https://generativelanguage.googleapis.com/v1beta/openai"
    });
    expect(body["enable_thinking"]).toBeUndefined();
  });
});

describe("model route parse", () => {
  test("parses json complexity", () => {
    const r = parseModelRoute({ intent: "execution", complexity: "complex", tool: "shell.run" });
    expect(r?.complexity).toBe("complex");
    expect(r?.source).toBe("model");
  });
});
