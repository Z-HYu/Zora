import { describe, expect, test } from "bun:test";
import { parseModelRoute } from "../src/agent/routing/task-router";
import { buildInferencePolicy } from "../src/models/policy";
import { mergeCapability } from "../src/models/capability";

describe("task_router + policy", () => {
  test("rejects incomplete, contradictory and invented tool scopes", () => {
    for (const value of [
      { complexity: "complex" },
      { intent: "execution", complexity: "complex" },
      { intent: "execution", complexity: "simple", tool: "unknown.tool" },
      { intent: "execution", complexity: "complex", tools: ["file.read", "zora.history.delete"] },
      { intent: "execution", complexity: "complex", tools: ["file.read"], tool: "image.generate" },
      { intent: "execution", complexity: "complex", tools: [] },
      { intent: "execution", complexity: "simple", tool: "zora.history.delete" },
      { intent: "execution", complexity: "complex", toolNames: ["shell.run"] },
      { intent: "planning", complexity: "complex", tool: "shell.run" },
      { intent: "conversation", complexity: "simple", skillId: "file-organizer" },
      { intent: "execution", complexity: "complex", skillId: "zora-self-management" },
    ]) expect(parseModelRoute(value)).toBeNull();
  });

  test("a model reason cannot select a privileged path", () => {
    expect(parseModelRoute({ intent: "information", complexity: "simple", reason: "image_direct" }))
      .toMatchObject({ intent: "information", reason: "model_route" });
  });

  test("simple policy may suppress prompt; still surfaces model reasoning if any", () => {
    const cap = mergeCapability({
      provider: "deepseek",
      supportsThinking: true,
      supportsDisableThinking: false
    });
    const p = buildInferencePolicy("simple", cap);
    expect(p.thinking).toBe("off");
    expect(p.dropReasoningEvents).toBe(false);
    expect(p.promptSuppressThinking).toBe(true);
    expect(p.allowTools).toBe(false);
  });

  test("simple + can disable → no prompt suppress", () => {
    const cap = mergeCapability({
      provider: "openai",
      supportsThinking: true,
      supportsDisableThinking: true
    });
    const p = buildInferencePolicy("simple", cap);
    expect(p.promptSuppressThinking).toBe(false);
  });
});
