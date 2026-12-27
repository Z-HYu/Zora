import { t } from "../i18n/locale";
import { sqlite } from "../database/db";

export interface HistoryTarget {
  id: string;
  updated_at: number;
  latest_run_id: string | null;
}

interface HistoryRow extends HistoryTarget {
  pending: number;
  active: number;
  interrupted: number;
}

export function unchanged(a: HistoryTarget | undefined, b: HistoryTarget) {
  return a !== undefined && a.updated_at === b.updated_at && a.latest_run_id === b.latest_run_id;
}

/** Review one row per conversation. Any pending approval or live run protects the whole thread. */
export function inspectHistory(threadId: string, cutoff: number) {
  const rows = sqlite.query<HistoryRow, [string, number]>(`
    SELECT t.id, t.updated_at, latest.id AS latest_run_id,
      EXISTS(SELECT 1 FROM runs r JOIN approvals a ON a.run_id=r.id
        WHERE r.thread_id=t.id AND a.status='pending') AS pending,
      EXISTS(SELECT 1 FROM runs r WHERE r.thread_id=t.id
        AND r.status NOT IN ('completed','failed','cancelled')) AS active,
      EXISTS(SELECT 1 FROM event_log e WHERE e.run_id=latest.id AND e.type='run.cancelled'
        AND json_extract(e.payload_json,'$.reason')='interrupted') AS interrupted
    FROM threads t LEFT JOIN runs latest ON latest.id=(
      SELECT id FROM runs WHERE thread_id=t.id ORDER BY run_seq DESC LIMIT 1
    )
    WHERE t.id<>? AND t.updated_at<? ORDER BY t.updated_at,t.id`).all(threadId, cutoff);

  const targets: HistoryTarget[] = [];
  let pending = 0;
  let active = 0;
  let interruptedCount = 0;
  for (const row of rows) {
    if (row.pending) {
      pending++;
    } else if (row.active) {
      active++;
    } else {
      interruptedCount += row.interrupted;
      targets.push(row);
    }
  }
  const protectedGroups = [
    pending ? t("history.pending", pending) : "",
    active ? t("history.active", active) : "",
  ].filter(Boolean);
  const retained = protectedGroups.length ? t("history.retained", protectedGroups.join(t("list.separator"))) : "";
  return { targets, interruptedCount, retained };
}
