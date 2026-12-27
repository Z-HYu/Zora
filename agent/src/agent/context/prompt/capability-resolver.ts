import { managementTools, SELF_MANAGEMENT } from "../../../skills/selfManagementIntent";
import { getAutomationAdapter, LinuxAutomationAdapter } from "../../../automation";
import { modelRouter, validateEndpointPrivacy } from "../../../models/router";
import type { ModelBackend } from "../../../models/types";
import { policyEngine } from "../../../policies/engine";
import { isKillSwitchEngaged } from "../../../security/kill";
import { toolRegistry } from "../../../tools/registry";
import type { Tool } from "../../../tools/types";
import type { RunState } from "../../run/state";

export type CapabilityStatus =
  | "available" | "configured" | "requires_approval" | "not_configured"
  | "blocked_by_privacy" | "blocked_by_policy" | "paused" | "unsupported";

export interface CapabilitySnapshot {
  chatModel: string;
  imageModel?: string;
  capabilities: { name: string; status: CapabilityStatus }[];
  /** Eligible for this session, before applying the current turn's narrower scope. */
  eligibleTools: Tool[];
}

// Only include model identifiers, never display names, URLs, keys or arbitrary instructions.
function modelLabel(value: unknown): string {
  return typeof value === "string" && /^[a-z0-9][a-z0-9._:/-]{0,95}$/i.test(value) &&
    !value.includes("://") ? value : "unknown";
}

export class CapabilityResolver {
  resolve(state: RunState, backend: ModelBackend = modelRouter.getBackend(state.modelId)): CapabilitySnapshot {
    const registered = toolRegistry.listTools().filter(tool =>
      !managementTools.has(tool.name) || (!state.remote && !state.browser && state.activeSkillId === SELF_MANAGEMENT));
    const image = registered.some((t) => t.name === "image.generate")
      ? modelRouter.getActiveImageEndpoint() : null;
    const paused = isKillSwitchEngaged();
    const eligibleTools: Tool[] = [];
    const capabilities = registered.map((tool) => {
      const decision = policyEngine.evaluate(tool.name, tool.risk, state.privacyMode, {
        remote: state.remote
      });
      let status: CapabilityStatus;
      if (paused) status = "paused";
      else if (decision === "denied") status = "blocked_by_policy";
      else if (tool.name === "image.generate" && !image) status = "not_configured";
      else if (tool.name === "image.generate" && image &&
        !validateEndpointPrivacy(image.endpoint, state.privacyMode).allowed) {
        status = "blocked_by_privacy";
      } else if (tool.name === "screen.capture" && getAutomationAdapter() instanceof LinuxAutomationAdapter) {
        status = "unsupported";
      } else {
        status = decision === "requires_approval" ? decision
          : tool.name === "image.generate" ? "configured" : "available";
        eligibleTools.push(tool);
      }
      return { name: tool.name, status };
    });
    return {
      chatModel: backend.type === "mock" ? "mock"
        : modelLabel("modelId" in backend ? backend.modelId : backend.id),
      imageModel: image ? modelLabel(image.modelId) : undefined,
      capabilities,
      eligibleTools
    };
  }
}

export const capabilityResolver = new CapabilityResolver();
