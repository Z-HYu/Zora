import fs from "fs";
import path from "path";
import { getIdentityDir } from "../devices/identity";

export interface SecurityPolicy {
  /** `null` means every registered tool is eligible (still subject to denylist + risk). */
  allowlist: string[] | null;
  denylist: string[];
}

const DEFAULT_POLICY: SecurityPolicy = {
  allowlist: null,
  denylist: []
};

function policyPath(): string {
  return path.join(getIdentityDir(), "security-policy.json");
}

export function getSecurityPolicy(): SecurityPolicy {
  try {
    const file = policyPath();
    if (fs.existsSync(file)) {
      const parsed = JSON.parse(fs.readFileSync(file, "utf8")) as Partial<SecurityPolicy>;
      return {
        allowlist: Array.isArray(parsed.allowlist) ? parsed.allowlist.map(String) : null,
        denylist: Array.isArray(parsed.denylist) ? parsed.denylist.map(String) : []
      };
    }
  } catch {
    // default
  }
  return { ...DEFAULT_POLICY, denylist: [] };
}

export function setSecurityPolicy(next: {
  allowlist?: string[] | null;
  denylist?: string[];
}): SecurityPolicy {
  const current = getSecurityPolicy();
  const policy: SecurityPolicy = {
    allowlist:
      next.allowlist === undefined ? current.allowlist : next.allowlist,
    denylist: next.denylist === undefined ? current.denylist : next.denylist
  };
  const file = policyPath();
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, JSON.stringify(policy, null, 2), "utf8");
  return policy;
}

export function resetSecurityPolicy(): void {
  try {
    const file = policyPath();
    if (fs.existsSync(file)) fs.unlinkSync(file);
  } catch {
    // ignore
  }
}

export function isToolDenied(toolName: string): boolean {
  const policy = getSecurityPolicy();
  if (policy.denylist.includes(toolName)) return true;
  if (policy.allowlist !== null && !policy.allowlist.includes(toolName)) {
    return true;
  }
  return false;
}
