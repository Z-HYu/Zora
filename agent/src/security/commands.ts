import { t } from "../i18n/locale";
import type { ZoraCommand } from "../events/protocol";
import { isLocalAdmin } from "../devices/access";
import { auditRepository } from "../database/repository";
import { exportAudit } from "./audit_export";
import {
  engageKillSwitch,
  getKillSwitchState,
  resumeKillSwitch
} from "./kill";
import { getSecurityPolicy, setSecurityPolicy } from "./policy";

export interface SecurityCommandDeps {
  send: (ws: unknown, event: Record<string, unknown>) => void;
  broadcast?: (event: Record<string, unknown>) => void;
}

function event(type: string, payload: unknown) {
  return {
    schema_version: "zora.event.v1",
    event_id: crypto.randomUUID(),
    type,
    seq: 0,
    created_at: Date.now(),
    source: "system",
    scope: "local",
    payload
  };
}

export function handleSecurityCommand(
  ws: unknown,
  cmd: ZoraCommand,
  deps: SecurityCommandDeps
): boolean {
  const { type, payload } = cmd;
  if (!type.startsWith("security.") && type !== "audit.export") {
    return false;
  }

  try {
    switch (type) {
      case "security.status": {
        deps.send(
          ws,
          event("security.status_response", {
            kill: getKillSwitchState(),
            policy: getSecurityPolicy()
          })
        );
        return true;
      }
      case "security.kill": {
        if (!isLocalAdmin(ws)) {
          deps.send(ws, event("security.error", { error: "local_admin_required", message: t("host.localAdmin") }));
          return true;
        }
        const reason =
          typeof payload?.reason === "string" ? payload.reason : undefined;
        const kill = engageKillSwitch(reason);
        auditRepository.addAuditEvent(undefined, "user_local", "security.kill", kill);
        const evt = event("security.kill_changed", { kill });
        deps.broadcast?.(evt);
        deps.send(ws, evt);
        return true;
      }
      case "security.resume": {
        if (!isLocalAdmin(ws)) {
          deps.send(ws, event("security.error", { error: "local_admin_required", message: t("host.localAdmin") }));
          return true;
        }
        const kill = resumeKillSwitch();
        auditRepository.addAuditEvent(undefined, "user_local", "security.resume", kill);
        const evt = event("security.kill_changed", { kill });
        deps.broadcast?.(evt);
        deps.send(ws, evt);
        return true;
      }
      case "security.policy.get": {
        deps.send(
          ws,
          event("security.policy_response", getSecurityPolicy())
        );
        return true;
      }
      case "security.policy.set": {
        if (!isLocalAdmin(ws)) {
          deps.send(ws, event("security.error", { error: "local_admin_required", message: t("host.localAdmin") }));
          return true;
        }
        const allowlist = Object.prototype.hasOwnProperty.call(
          payload ?? {},
          "allowlist"
        )
          ? (payload.allowlist as string[] | null)
          : undefined;
        const denylist = Array.isArray(payload?.denylist)
          ? (payload.denylist as string[])
          : undefined;
        const policy = setSecurityPolicy({ allowlist, denylist });
        auditRepository.addAuditEvent(
          undefined,
          "user_local",
          "security.policy.set",
          policy
        );
        const evt = event("security.policy_response", policy);
        deps.broadcast?.(evt);
        deps.send(ws, evt);
        return true;
      }
      case "audit.export": {
        if (!isLocalAdmin(ws)) {
          deps.send(ws, event("security.error", { error: "local_admin_required", message: t("host.localAdmin") }));
          return true;
        }
        const exported = exportAudit({
          since:
            typeof payload?.since === "number" ? payload.since : undefined,
          until:
            typeof payload?.until === "number" ? payload.until : undefined,
          limit:
            typeof payload?.limit === "number" ? payload.limit : undefined
        });
        deps.send(ws, event("audit.export_response", exported));
        return true;
      }
      default:
        deps.send(
          ws,
          event("error", { code: "UNKNOWN_SECURITY_COMMAND", type, message: t("security.unknownCommand", type) })
        );
        return true;
    }
  } catch (err) {
    const error = err instanceof Error ? err.message : String(err);
    deps.send(ws, event("security.error", { error, message: t("security.operationFailed") }));
    return true;
  }
}
