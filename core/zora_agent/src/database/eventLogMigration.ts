import type { Database } from "bun:sqlite";

const optionalColumns = ["thread_id", "trace_id", "parent_event_id"];

function missingColumns(sqlite: Database): string[] {
  const columns = sqlite.query<{ name: string }, []>("PRAGMA table_info(event_log)").all();
  return optionalColumns.filter((name) => !columns.some((column) => column.name === name));
}

// Check the actual columns before relying on or removing a named index.
function hasRunSeqIndex(sqlite: Database, name: string, unique: boolean): boolean {
  const index = sqlite.query<{ isUnique: number; partial: number }, [string]>(
    `SELECT "unique" AS isUnique, partial FROM pragma_index_list('event_log') WHERE name = ?`
  ).get(name);
  if (!index) return false;
  const keys = sqlite.query<{ name: string; coll: string }, [string]>(
    "SELECT name, coll FROM pragma_index_xinfo(?) WHERE key = 1 ORDER BY seqno"
  ).all(name);
  if (index.isUnique !== Number(unique) || index.partial || keys.length !== 2 ||
      keys[0]?.name !== "run_id" || keys[1]?.name !== "seq" ||
      keys.some((key) => key.coll !== "BINARY")) {
    throw new Error(`Unexpected event_log index definition: ${name}`);
  }
  return true;
}

/**
 * Upgrade the event log in place. SQLite enforces uniqueness when building the
 * index. Any failure rolls back all schema changes without rewriting history.
 */
export function migrateEventLog(sqlite: Database): void {
  sqlite.transaction(() => {
    const missing = missingColumns(sqlite);
    const legacy = hasRunSeqIndex(sqlite, "idx_event_log_run_seq", false);
    const unique = hasRunSeqIndex(sqlite, "uq_event_log_run_seq", true);
    if (unique && !legacy && !missing.length) return;

    // Use the same whitespace rules as run.create and Replay V2.
    const runs = sqlite.query<{ run_id: string }, []>("SELECT DISTINCT run_id FROM event_log").all();
    if (runs.some(({ run_id }) => typeof run_id !== "string" || !run_id.trim())) {
      throw new Error("Invalid event_log run_id");
    }
    if (sqlite.query(
      "SELECT 1 FROM event_log WHERE typeof(seq) != 'integer' OR seq < 1 OR seq > ? LIMIT 1"
    ).get(Number.MAX_SAFE_INTEGER)) {
      throw new Error("Invalid event_log seq");
    }

    for (const column of missing) {
      sqlite.run(`ALTER TABLE event_log ADD COLUMN ${column} TEXT`);
    }
    if (!unique) sqlite.run("CREATE UNIQUE INDEX uq_event_log_run_seq ON event_log(run_id, seq)");
    if (legacy) sqlite.run("DROP INDEX idx_event_log_run_seq");

    if (missingColumns(sqlite).length || !hasRunSeqIndex(sqlite, "uq_event_log_run_seq", true)) {
      throw new Error("Incomplete event_log migration");
    }
  }).immediate();
}
