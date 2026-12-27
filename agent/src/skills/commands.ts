import { t } from "../i18n/locale";
import { createHash, randomUUID } from "node:crypto";
import { z } from "zod";
import { sqlite } from "../database/db";
import { auditRepository } from "../database/repository";
import { isLocalAdmin } from "../devices/access";
import { previewSkillTriggers } from "./matcher";
import { check, SkillError, skillId, type SkillMetadata } from "./pack";
import { DELETE, SELF_MANAGEMENT } from "./selfManagementIntent";
import { skillRegistry as registry } from "./registry";
import { toolRegistry } from "../tools/registry";

const target = z.object({ id: skillId, revision: z.number().int().nonnegative() }).strict();
const digest = z.string().regex(/^[a-f0-9]{64}$/);
const writes = new Set([
  "skill.import.commit",
  "skill.uninstall",
  "skill.rollback",
  "skill.configure",
  "skill.toggle",
  "skill.rescan",
]);
// Expose a compact permission summary without sending instructions or tool inputs to list clients.
function permissionProfile(m: SkillMetadata) {
  if (m.id === SELF_MANAGEMENT && m.tools.includes(DELETE)) return "delete_approval";
  const risks = [...m.permissions.map(p => p.risk), ...m.tools.map(name => toolRegistry.getTool(name)?.risk)];
  if (risks.some(r => r === "high" || r === "critical")) return "high";
  if (!risks.length) return "none";
  if (m.tools.length && m.tools.every(t => t === "file.read" || t === "memory.search") &&
      risks.every(r => r === "low")) return "read_only";
  return "declared";
}

function summaries() {
  return registry.getSkills().map(({ metadata: m, source, enabled, auto, issue, revision, digest }) => ({
    id: m.id,
    name: m.name,
    version: m.version,
    description: m.description,
    permission_profile: permissionProfile(m),
    source,
    enabled,
    auto,
    issue,
    revision,
    digest,
  }));
}

function execute(ws: object, type: string, payload: unknown): Record<string, unknown> {
  switch (type) {
    case "skill.list":
      return { skills: summaries(), can_manage: isLocalAdmin(ws) };
    case "skill.detail": {
      const p = z.object({ id: skillId, digest: digest.nullish() }).strict().parse(payload);
      return registry.detail(p.id, p.digest ?? undefined);
    }
    case "skill.match.preview": {
      const p = z.object({ input: z.string().trim().min(1).max(4096) }).strict().parse(payload);
      return previewSkillTriggers(p.input);
    }
    case "skill.import.preview": {
      const p = z.object({ path: z.string().min(1).max(4096) }).strict().parse(payload);
      const preview = registry.preview(p.path, ws);
      return {
        ...preview,
        tools_available: preview.tools.map((name) => ({
          name,
          risk: toolRegistry.getTool(name)?.risk ?? t("skill.unavailable"),
        })),
      };
    }
    case "skill.import.cancel":
      registry.discard(ws);
      return {};
    case "skill.import.commit": {
      const p = z.object({ token: z.string().uuid(), enabled: z.boolean().default(false) }).strict().parse(
        payload,
      );
      return { id: registry.commit(p.token, ws, p.enabled) };
    }
    case "skill.rescan":
      return { errors: registry.scan() };
    case "skill.toggle": {
      const p = target.extend({ enabled: z.boolean() }).parse(payload);
      registry.toggleSkill(p.id, p.enabled, p.revision);
      return { id: p.id, enabled: p.enabled };
    }
    case "skill.configure": {
      const p = target.extend({ auto: z.boolean() }).parse(payload);
      registry.configure(p.id, p.auto, p.revision);
      return { id: p.id, auto: p.auto };
    }
    case "skill.rollback": {
      const p = target.extend({ digest }).parse(payload);
      registry.rollback(p.id, p.digest, p.revision);
      return { id: p.id, digest: p.digest };
    }
    case "skill.uninstall": {
      const p = target.parse(payload);
      const affected = sqlite.query(
        "SELECT run_id FROM skill_activations WHERE skill_id=? AND status='activated'",
      ).all(p.id);
      registry.uninstall(p.id, p.revision);
      return { id: p.id, affected, retained: ["source", "history", "artifacts"] };
    }
    default:
      throw new SkillError("UNKNOWN_COMMAND", t("skill.unsupported"));
  }
}

export function skillCommand(
  ws: object,
  type: string,
  payload: unknown,
  commandId: string,
  changed: () => void,
) {
  const event = (kind: string, data: object) => ({
    schema_version: "zora.event.v1",
    type: kind,
    event_id: randomUUID(),
    seq: 0,
    created_at: Date.now(),
    source: "system",
    scope: "local",
    payload: { command_id: commandId, ...data },
  });
  try {
    check(isLocalAdmin(ws) || type === "skill.list", t("skill.desktop"), "FORBIDDEN");
    check(commandId && commandId.length <= 256, t("skill.invalidCommand"), "INVALID_COMMAND");
    const write = writes.has(type);
    const fingerprint = createHash("sha256").update(JSON.stringify([type, payload])).digest("hex");
    const prior = write && sqlite.query<{ fingerprint: string; result: string }, [string]>(
      "SELECT fingerprint,result FROM skill_commands WHERE command_id=?",
    ).get(commandId);
    if (prior) {
      check(prior.fingerprint === fingerprint, t("skill.duplicate"), "CONFLICT");
      return event("skill.response", JSON.parse(prior.result));
    }
    const result = execute(ws, type, payload);
    if (write) {
      sqlite.run("INSERT INTO skill_commands VALUES(?,?,?,?)", [
        commandId,
        fingerprint,
        JSON.stringify(result),
        Date.now(),
      ]);
      sqlite.run("DELETE FROM skill_commands WHERE created_at<?", [Date.now() - 86400000]);
      auditRepository.addAuditEvent(undefined, "user_local", type, {
        id: result["id"],
        command_id: commandId,
      });
      changed();
    }
    return event(type === "skill.list" ? "skill.list_response" : "skill.response", result);
  } catch (error) {
    const code = error instanceof SkillError ? error.code : "INVALID_REQUEST";
    const message = error instanceof SkillError ? error.message : t("skill.error");
    auditRepository.addAuditEvent(undefined, "user_local", "skill.validation_failed", {
      command: type,
      code,
    });
    return event("skill.error", { code, message });
  }
}
