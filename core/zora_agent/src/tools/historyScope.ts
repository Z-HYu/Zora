import { runStore } from "../agent/store";
import { sqlite } from "../database/db";

export interface HistoryTarget {
  id: string;
  updated_at: number;
  created_at: number;
  status: string;
  last_activity: number;
}

interface HistoryRow extends HistoryTarget {
  pending: number;
  busy: number;
}

export function unchanged(a: HistoryTarget | undefined, b: HistoryTarget) {
  return a !== undefined && a.created_at === b.created_at && a.updated_at === b.updated_at &&
    a.status === b.status && a.last_activity === b.last_activity;
}

// Read metadata only. A crashed stream may have persisted messages or events
// after its last run status update. Don't age it based on the start time alone.
function historyRows(runId: string, before: number, startup = false) {
  return sqlite.query<HistoryRow, [string, number]>(`
    SELECT r.id, r.updated_at, r.created_at, r.status,
      CASE WHEN r.status='running' THEN MAX(r.updated_at, r.created_at,
        COALESCE((SELECT MAX(created_at) FROM messages WHERE run_id=r.id),0),
        COALESCE((SELECT created_at FROM event_log WHERE run_id=r.id ORDER BY seq DESC LIMIT 1),0),
        COALESCE((SELECT MAX(COALESCE(completed_at,created_at)) FROM tool_calls WHERE run_id=r.id),0)
      ) ELSE r.updated_at END AS last_activity,
      EXISTS(SELECT 1 FROM approvals a WHERE a.run_id=r.id AND a.status='pending') AS pending,
      EXISTS(SELECT 1 FROM tool_calls t WHERE t.run_id=r.id
        AND t.status IN ('requested','running')) AS busy
    FROM runs r WHERE r.id<>? AND r.updated_at<? ${startup ? "AND r.status='running'" : ""}
    ORDER BY r.updated_at,r.id`).all(runId, before);
}

// Capture only after the singleton host has acquired its lock, before accepting
// commands. Absence from the in-memory store alone never authorizes deletion.
const interrupted = new Map<string, HistoryTarget>();
export function captureInterruptedHistory(startedAt: number) {
  interrupted.clear();
  for (const row of historyRows("", startedAt, true)) {
    if (!row.pending && !row.busy && row.last_activity < startedAt && !runStore.get(row.id)) {
      interrupted.set(row.id, row);
    }
  }
}

const terminal = new Set(["completed", "failed", "cancelled"]);

export function inspectHistory(runId: string, cutoff: number) {
  const targets: HistoryTarget[] = [];
  let pending = 0;
  let active = 0;
  let interruptedCount = 0;
  for (const row of historyRows(runId, cutoff)) {
    if (row.last_activity >= cutoff) continue;
    const live = runStore.get(row.id);
    if (row.pending || live?.pendingApprovalId || row.status === "waiting_for_approval") {
      pending++;
    } else if (row.status === "running" && !live && !row.busy && unchanged(interrupted.get(row.id), row)) {
      interruptedCount++;
      targets.push(row);
    } else if (terminal.has(row.status) && !row.busy &&
               (!live || (terminal.has(live.status) && !live.approvedToolCall))) {
      targets.push(row);
    } else {
      active++;
    }
  }
  const protectedGroups = [
    pending ? `${pending} 条待审批` : "",
    active ? `${active} 条尚未结束` : "",
  ].filter(Boolean);
  const retained = protectedGroups.length ? `已保留受保护的对话（${protectedGroups.join("，")}）。` : "";
  return { targets, interruptedCount, retained };
}
