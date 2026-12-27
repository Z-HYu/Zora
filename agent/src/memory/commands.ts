import { t } from "../i18n/locale";
import type { ZoraEvent, ZoraEventType } from "../events/protocol";
import { createZoraEvent } from "../events/protocol";
import { auditRepository } from "../database/repository";
import { memoryStore, MemoryValidationError } from "./store";
import type { MemoryKind, MemoryScope, PrivacyClass } from "./types";

export interface MemoryCommandDeps {
  send: (ws: unknown, evt: ZoraEvent) => void;
  broadcast?: (evt: ZoraEvent) => void;
}

const memorySeqCounter = { seq: 1 };
function makeMemoryEvent(type: ZoraEventType, payload: unknown): ZoraEvent {
  return createZoraEvent(type, memorySeqCounter.seq++, payload, { source: "system" });
}

export function handleMemoryCommand(
  ws: unknown,
  type: string,
  payload: unknown,
  deps: MemoryCommandDeps
): boolean {
  if (!type.startsWith("memory.")) return false;
  const p = (payload && typeof payload === "object" ? payload : {}) as Record<string, unknown>;

  try {
    switch (type) {
      case "memory.list": {
        const kinds = Array.isArray(p["kinds"])
          ? (p["kinds"].filter((k): k is MemoryKind => typeof k === "string"))
          : undefined;
        const limit = typeof p["limit"] === "number" ? p["limit"] : 50;
        const items = memoryStore.list({ kinds, limit, includeSensitive: true });
        deps.send(ws, makeMemoryEvent("memory.list_response", { items }));
        return true;
      }

      case "memory.search": {
        const text = typeof p["text"] === "string" ? p["text"] : String(p["query"] ?? "");
        const kinds = Array.isArray(p["kinds"])
          ? (p["kinds"].filter((k): k is MemoryKind => typeof k === "string"))
          : undefined;
        const limit = typeof p["limit"] === "number" ? p["limit"] : 10;
        const hits = memoryStore.search({ text, kinds, limit, includeSensitive: true });
        auditRepository.addAuditEvent(undefined, "user_local", "memory.searched", {
          query: text,
          count: hits.length
        });
        deps.send(ws, makeMemoryEvent("memory.search_response", { query: text, hits }));
        return true;
      }

      case "memory.write": {
        const kind = (typeof p["kind"] === "string" ? p["kind"] : "fact") as MemoryKind;
        const content = typeof p["content"] === "string" ? p["content"] : "";
        const summary = typeof p["summary"] === "string" ? p["summary"] : undefined;
        const scope = (typeof p["scope"] === "string" ? p["scope"] : "device") as MemoryScope;
        const privacyClass = (typeof p["privacy_class"] === "string"
          ? p["privacy_class"]
          : "private") as PrivacyClass;
        const pinned = p["pinned"] === true;
        const ttlMs = typeof p["ttl_ms"] === "number" ? p["ttl_ms"] : undefined;
        const metadata =
          p["metadata"] && typeof p["metadata"] === "object"
            ? (p["metadata"] as Record<string, unknown>)
            : {};

        const { item, deduplicated } = memoryStore.write({
          kind,
          content,
          summary,
          source: "user",
          scope,
          privacyClass,
          pinned,
          ttlMs,
          metadata
        });
        auditRepository.addAuditEvent(
          typeof metadata["runId"] === "string" ? metadata["runId"] : undefined,
          "user_local",
          "memory.written",
          { id: item.id, kind: item.kind, deduplicated }
        );
        deps.send(
          ws,
          makeMemoryEvent("memory.write_response", { item, deduplicated })
        );
        if (deps.broadcast) {
          deps.broadcast(makeMemoryEvent("memory.written", { item, deduplicated }));
        }
        return true;
      }

      case "memory.delete": {
        const id = typeof p["id"] === "string" ? p["id"] : "";
        const ok = id ? memoryStore.softDelete(id) : false;
        if (ok) {
          auditRepository.addAuditEvent(undefined, "user_local", "memory.deleted", { id });
        }
        deps.send(ws, makeMemoryEvent("memory.delete_response", { id, ok }));
        if (ok && deps.broadcast) {
          deps.broadcast(makeMemoryEvent("memory.deleted", { id }));
        }
        return true;
      }

      default:
        deps.send(
          ws,
          makeMemoryEvent("memory.error", {
            code: "UNKNOWN_MEMORY_COMMAND",
            message: t("memory.unknownCommand", type)
          })
        );
        return true;
    }
  } catch (err) {
    const code = err instanceof MemoryValidationError ? err.code : "MEMORY_ERROR";
    const message = err instanceof MemoryValidationError ? err.message : t("memory.operationFailed");
    deps.send(ws, makeMemoryEvent("memory.error", { code, message }));
    return true;
  }
}
