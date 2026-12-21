import { findClientById } from "./pairing";
import { identifySocket, socketIdentity } from "./presence";

const PUBLIC_COMMANDS = new Set(["device.pair", "device.hello"]);

/** Node-side admin actions. LAN Control must not invoke these. */
const LOCAL_ADMIN_ONLY = new Set([
  "device.pairing.start",
  "device.revoke",
  "run.create",
  "model.add",
  "model.update",
  "model.delete",
  "model.activate",
  "model.test",
  "security.kill",
  "security.resume",
  "security.policy.set",
  "audit.export",
  "memory.write",
  "memory.delete",
  "artifact.reveal"
]);

export function isLocalAdmin(ws: unknown): boolean {
  return socketIdentity(ws)?.kind === "local_ui";
}

export function isPairedControl(ws: unknown): boolean {
  const id = socketIdentity(ws);
  if (id?.kind !== "paired" || !id.clientId) return false;
  return Boolean(findClientById(id.clientId));
}

function livePairedIdentity(ws: unknown): boolean {
  const id = socketIdentity(ws);
  if (id?.kind !== "paired") return false;
  if (id.clientId && findClientById(id.clientId)) return true;
  identifySocket(ws, { kind: "untrusted" });
  return false;
}

export function authorizeWsCommand(
  ws: unknown,
  type: string
): { ok: true } | { ok: false; error: string } {
  if (PUBLIC_COMMANDS.has(type)) return { ok: true };
  if (isLocalAdmin(ws)) return { ok: true };
  if (livePairedIdentity(ws)) {
    if (LOCAL_ADMIN_ONLY.has(type) || type.startsWith("plugin.") || (type.startsWith("skill.") && type !== "skill.list")) {
      return {
        ok: false,
        error:
          type === "run.create" ? "use_device_command" : "local_admin_required"
      };
    }
    return { ok: true };
  }
  return { ok: false, error: "not_authenticated" };
}
