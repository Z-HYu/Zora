import { describe, expect, test } from "bun:test";
import { classifyTaskHeuristic } from "../src/agent/routing/task-router";
import { buildInferencePolicy } from "../src/models/policy";
import { mergeCapability } from "../src/models/capability";

describe("task_router + policy", () => {
  test("hi is simple", () => {
    expect(classifyTaskHeuristic("hi").complexity).toBe("simple");
  });

  test("read is complex", () => {
    expect(classifyTaskHeuristic("read README.md").complexity).toBe("complex");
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
