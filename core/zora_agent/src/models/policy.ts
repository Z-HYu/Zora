import type { ModelCapability } from "./capability";

export type TaskComplexity = "simple" | "complex";
export type ThinkingMode = "off" | "on" | "auto";
export type TaskIntent = "conversation" | "capability_query" | "information" | "planning" | "execution";
export type ToolMode = "none" | "selective" | "full";

export interface TaskPlan {
  intent: TaskIntent;
  complexity: TaskComplexity;
  thinking?: ThinkingMode;
  /** Execution only. Omitted for an open-ended task, empty to forbid all calls. */
  toolNames?: readonly string[];
}

export interface InferencePolicy extends TaskPlan {
  toolMode: ToolMode;
  allowTools: boolean;
  thinking: ThinkingMode;
  promptSuppressThinking: boolean;
  dropReasoningEvents: boolean;
  capability: ModelCapability;
}

/** The same scope applies to tool discovery and to both structured and text tool calls. */
export function permitsTool(policy: InferencePolicy, name: string): boolean {
  return policy.intent === "execution" && policy.allowTools &&
    (policy.toolMode === "full" ||
      (policy.toolMode === "selective" && policy.toolNames?.includes(name) === true));
}

export function buildInferencePolicy(
  task: TaskPlan | TaskComplexity,
  capability: ModelCapability
): InferencePolicy {
  // Legacy callers such as the summarizer only supply complexity, never authority.
  const plan: TaskPlan = typeof task === "string"
    ? { complexity: task, intent: "information" }
    : task;
  const toolNames = plan.intent === "execution" ? plan.toolNames : [];
  const toolMode = toolNames === undefined ? "full" : toolNames.length ? "selective" : "none";
  const requested = plan.thinking ?? (plan.complexity === "simple" ? "off" : "auto");
  const override = capability.parameters?.["thinking"];
  const preference = override === "on" || override === "off" ? override
    : requested === "auto" ? capability.defaultThinking : requested;
  const thinking = capability.supportsThinking && preference !== "off" ? "on" : "off";

  return {
    intent: plan.intent,
    complexity: plan.complexity,
    toolNames,
    toolMode,
    allowTools: toolMode !== "none",
    thinking,
    promptSuppressThinking: thinking === "off" &&
      capability.supportsThinking && !capability.supportsDisableThinking,
    // Always surface real reasoning chunks when the model sends them.
    dropReasoningEvents: false,
    capability
  };
}
