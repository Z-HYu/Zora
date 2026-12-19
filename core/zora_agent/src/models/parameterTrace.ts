import type { InferencePolicy } from "./policy";

// Explicit allowlist. Never include messages, headers, custom request bodies or credentials.
export function requestControls(body: Record<string, unknown>) {
  const fields: Record<string, unknown> = {};
  for (const key of ["thinking", "enable_thinking", "reasoning_effort", "think", "temperature"]) {
    if (body[key] !== undefined) fields[key] = body[key];
  }
  return fields;
}

export function modelParameterTrace(
  policy: InferencePolicy, resolved: Record<string, unknown>, reasoningObserved: boolean
) {
  const warnings: string[] = [];
  const effort = policy.capability.parameters?.["reasoningEffort"];
  if (policy.thinking === "off" && reasoningObserved) warnings.push("THINKING_STILL_OBSERVED");
  if (policy.thinking === "off" && policy.promptSuppressThinking) warnings.push("DISABLE_THINKING_UNVERIFIED");
  if (effort && policy.thinking === "off") warnings.push("EFFORT_INACTIVE");
  return {
    requested: { thinking: policy.thinking, ...(effort ? { reasoningEffort: effort } : {}) },
    resolved,
    actual: { reasoningObserved },
    warnings
  };
}
