import type { ModelCapability } from "./capability";

export type TaskComplexity = "simple" | "complex";
export type ThinkingMode = "off" | "on" | "auto";

export interface InferencePolicy {
  complexity: TaskComplexity;
  allowTools: boolean;
  thinking: ThinkingMode;
  /** When true, ContextBuilder should append「无需思考」prompt. */
  promptSuppressThinking: boolean;
  /**
   * Prefer not emitting reasoning when we requested thinking off.
   * If the model still streams reasoning, Runner should still emit (product: 有思考才展示).
   * Kept for metrics/logging; display path always shows real reasoning deltas.
   */
  dropReasoningEvents: boolean;
  capability: ModelCapability;
}

export function buildInferencePolicy(
  complexity: TaskComplexity,
  capability: ModelCapability
): InferencePolicy {
  if (complexity === "simple") {
    const cannotDisable =
      capability.supportsThinking && !capability.supportsDisableThinking;
    return {
      complexity: "simple",
      allowTools: false,
      thinking: "off",
      promptSuppressThinking: cannotDisable,
      // Do not hide model-produced reasoning if it still arrives.
      dropReasoningEvents: false,
      capability
    };
  }

  let thinking: ThinkingMode = capability.defaultThinking;
  if (thinking === "auto") {
    thinking = capability.supportsThinking ? "on" : "off";
  }

  return {
    complexity: "complex",
    allowTools: true,
    thinking,
    promptSuppressThinking:
      thinking === "off" &&
      capability.supportsThinking &&
      !capability.supportsDisableThinking,
    // Always surface real reasoning chunks when the model sends them.
    dropReasoningEvents: false,
    capability
  };
}
