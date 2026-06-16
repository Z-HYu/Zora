export class PolicyEngine {
  evaluate(toolName: string, risk: "low" | "medium" | "high", privacyMode: string): "approved" | "requires_approval" {
    if (risk === "high") {
      return "requires_approval";
    }
    if (risk === "medium") {
      const isLocal = privacyMode === "local" || privacyMode === "local_only" || privacyMode === "local-only";
      return isLocal ? "approved" : "requires_approval";
    }
    // "low"
    return "approved";
  }
}

export const policyEngine = new PolicyEngine();
