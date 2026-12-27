import { managementTools, SELF_MANAGEMENT } from "./selfManagementIntent";
import type { RiskLevel, RunState, ToolCallRequest } from "../agent/run/state";
import type { RouteResult } from "../agent/routing/task-router";
import { capabilityResolver } from "../agent/context/prompt/capability-resolver";
import { toolRegistry } from "../tools/registry";
import { skillRegistry } from "./registry";

export function scopedRoute(state: RunState, route: RouteResult): RouteResult {
  if (!state.skill) return route;
  const tools = state.skillDenied
    ? []
    : state.skill.metadata.tools.filter((name) => (!route.toolNames || route.toolNames.includes(name)));
  return { ...route, toolNames: tools };
}

export function effectiveRisk(state: RunState, call: ToolCallRequest): RiskLevel {
  // The built-in declares separate read and delete permissions. Only delete is high risk.
  if (state.activeSkillId === SELF_MANAGEMENT && managementTools.has(call.toolName)) {
    return toolRegistry.getTool(call.toolName)?.risk ?? "high";
  }
  const levels = [
    toolRegistry.getTool(call.toolName)?.risk ?? "medium",
    call.riskHint,
    ...(state.skill?.metadata.permissions.map((p) => p.risk) ?? []),
  ];
  return levels.includes("high") || levels.includes("critical")
    ? "high"
    : levels.includes("medium")
    ? "medium"
    : "low";
}

export function canDispatchSkill(state: RunState, call: ToolCallRequest) {
  if (
    managementTools.has(call.toolName) && (state.remote || state.browser || state.activeSkillId !== SELF_MANAGEMENT ||
      skillRegistry.getSkill(SELF_MANAGEMENT)?.source !== "builtin")
  ) return false;
  if (!state.skill) return !call.skillId;
  if (
    state.skillDenied || call.skillId !== state.activeSkillId ||
    !state.skill.metadata.tools.includes(call.toolName) || !skillRegistry.valid(state.skill)
  ) return false;
  const tool = capabilityResolver.resolve(state).eligibleTools.find((t) => t.name === call.toolName);
  if (!tool || !call.input || typeof call.input !== "object" || Array.isArray(call.input)) return false;
  const args = call.input as Record<string, unknown>;
  const schema = tool.inputSchema;
  if ((schema.required ?? []).some((name: string) => !Object.hasOwn(args, name))) return false;
  return Object.entries(args).every(([name, value]) => {
    if (!Object.hasOwn(schema.properties, name)) return false;
    const field = schema.properties[name];
    if (field.enum && !field.enum.includes(value)) return false;
    if (
      typeof value === "number" && (!Number.isFinite(value) || value < field.minimum || value > field.maximum)
    ) return false;
    return field.type === "integer"
      ? Number.isInteger(value)
      : field.type === "array"
      ? Array.isArray(value)
      : !field.type || typeof value === field.type;
  });
}
