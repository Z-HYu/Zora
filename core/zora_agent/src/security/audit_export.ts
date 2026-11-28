import { auditRepository } from "../database/repository";
import { redactValue } from "./redact";

export interface AuditExportQuery {
  since?: number;
  until?: number;
  limit?: number;
}

export interface AuditExportEvent {
  id: string;
  runId: string | null;
  actorId: string | null;
  eventType: string;
  payload: unknown;
  createdAt: number;
}

export function exportAudit(query: AuditExportQuery = {}): {
  exportedAt: number;
  count: number;
  events: AuditExportEvent[];
} {
  const rows = auditRepository.listAuditEvents(query);
  const events = rows.map((row) => ({
    id: row.id,
    runId: row.runId,
    actorId: row.actorId,
    eventType: row.eventType,
    payload: redactValue(row.payload),
    createdAt: row.createdAt
  }));
  return {
    exportedAt: Date.now(),
    count: events.length,
    events
  };
}
