import { isToolDenied } from "../security/policy";

export interface PolicyContext {
  /** Remote CommandEnvelope runs bump medium+ tools to approval. */
  remote?: boolean;
}

export type PolicyDecision = "approved" | "requires_approval" | "denied";

export class PolicyEngine {
  evaluate(
    toolName: string,
    risk: "low" | "medium" | "high",
    privacyMode: string,
    context: PolicyContext = {}
  ): PolicyDecision {
    if (isToolDenied(toolName)) {
      return "denied";
    }
    if (context.remote && risk !== "low") {
      return "requires_approval";
    }
    if (risk === "high") {
      return "requires_approval";
    }
    if (risk === "medium") {
      const isLocal =
        privacyMode === "local" ||
        privacyMode === "local_only" ||
        privacyMode === "local-only";
      return isLocal ? "approved" : "requires_approval";
    }
    return "approved";
  }
}

export const policyEngine = new PolicyEngine();
