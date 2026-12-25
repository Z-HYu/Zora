import { Database } from "bun:sqlite";
import fs from "node:fs";
import path from "node:path";
import { logger } from "../host";

/** Summary of duplicate `(run_id, seq)` keys found in `event_log`. */
export interface EventLogDuplicateRow {
  runId: string;
  seq: number;
  count: number;
}

/** Row violating persisted event identity (`seq >= 1` and non-empty `run_id`). */
export interface EventLogInvalidRow {
  id: string;
  runId: string;
  seq: number;
}

/** Per-run summary of sequence gaps or missing prefix starting from `seq = 1`. */
export interface EventLogGapSummary {
  runId: string;
  minSeq: number;
  maxSeq: number;
  distinctSeqs: number;
}

/** Diagnostic report produced before upgrading `event_log` to a unique index. */
export interface EventLogInspectionResult {
  totalRows: number;
  duplicates: EventLogDuplicateRow[];
  invalidRows: EventLogInvalidRow[];
  gaps: EventLogGapSummary[];
}

/** Result returned by {@link migrateEventLog}. */
export interface EventLogMigrationResult {
  alreadyMigrated: boolean;
  degradedLegacyMode: boolean;
  backupPath: string | null;
  inspection: EventLogInspectionResult;
}

/**
 * Thrown when `event_log` contains duplicate `(run_id, seq)` rows or invalid
 * identities and degraded legacy mode is not explicitly enabled.
 *
 * The original database is never modified or truncated. When a file-backed
 * backup was written prior to inspection failure, {@link backupPath} points to
 * it.
 */
export class EventLogMigrationError extends Error {
  readonly code = "EVENT_LOG_MIGRATION_FAILED";
  readonly backupPath: string | null;
  readonly duplicates: EventLogDuplicateRow[];
  readonly invalidRows: EventLogInvalidRow[];
  readonly gaps: EventLogGapSummary[];

  constructor(
    message: string,
    details: {
      backupPath: string | null;
      duplicates: EventLogDuplicateRow[];
      invalidRows: EventLogInvalidRow[];
      gaps: EventLogGapSummary[];
    }
  ) {
    super(message);
    this.name = "EventLogMigrationError";
    this.backupPath = details.backupPath;
    this.duplicates = details.duplicates;
    this.invalidRows = details.invalidRows;
    this.gaps = details.gaps;
  }
}

/**
 * Inspects `event_log` for duplicate `(run_id, seq)` pairs, invalid row
 * identities (`seq <= 0` or blank `run_id`), and per-run sequence gaps without
 * mutating the database.
 */
export function inspectEventLog(sqlite: Database): EventLogInspectionResult {
  const totalRow = sqlite
    .query<{ count: number }, []>("SELECT COUNT(*) AS count FROM event_log")
    .get();
  const duplicates = sqlite
    .query<EventLogDuplicateRow, []>(
      `SELECT run_id AS runId, seq, COUNT(*) AS count
       FROM event_log
       GROUP BY run_id, seq
       HAVING COUNT(*) > 1
       ORDER BY run_id, seq`
    )
    .all();
  const invalidRows = sqlite
    .query<EventLogInvalidRow, []>(
      `SELECT id, run_id AS runId, seq
       FROM event_log
       WHERE seq <= 0 OR TRIM(run_id) = ''
       ORDER BY run_id, seq`
    )
    .all();
  const gaps = sqlite
    .query<EventLogGapSummary, []>(
      `SELECT run_id AS runId, MIN(seq) AS minSeq, MAX(seq) AS maxSeq, COUNT(DISTINCT seq) AS distinctSeqs
       FROM event_log
       WHERE seq >= 1 AND TRIM(run_id) != ''
       GROUP BY run_id
       HAVING MIN(seq) != 1 OR MAX(seq) != COUNT(DISTINCT seq)
       ORDER BY run_id`
    )
    .all();
  return {
    totalRows: totalRow?.count ?? 0,
    duplicates,
    invalidRows,
    gaps
  };
}

function createBackup(sqlite: Database, dbPath: string): string {
  const base = `${dbPath}.pre-replay-v2.bak`;
  // Preserve prior recovery points without trusting their contents or freshness.
  const backupPath = fs.existsSync(base) ? `${base}.${crypto.randomUUID()}` : base;
  const tempDir = fs.mkdtempSync(`${base}.tmp-`);
  const snapshot = path.join(tempDir, "snapshot.db");
  try {
    sqlite.run("VACUUM INTO ?", [snapshot]);
    const backup = new Database(snapshot, { readonly: true });
    try {
      const checks = backup.query<{ integrity_check: string }, []>("PRAGMA integrity_check").all();
      if (checks.length !== 1 || checks[0]?.integrity_check !== "ok") {
        throw new Error("SQLite integrity check failed for event_log backup");
      }
    } finally {
      backup.close();
    }
    fs.renameSync(snapshot, backupPath);
    return backupPath;
  } finally {
    fs.rmSync(tempDir, { recursive: true, force: true });
  }
}

/**
 * Ensures the Replay V2 `event_log` columns and unique `(run_id, seq)` index.
 *
 * Non-empty file-backed databases are backed up non-destructively to
 * `<dbPath>.pre-replay-v2.bak` before migration, with a unique suffix if occupied.
 * Existing sequence gaps are logged and preserved untouched so Replay V2 surfaces `HISTORY_GAP` rather
 * than fabricating events. Duplicates or invalid rows (`seq <= 0` or empty
 * `run_id`) throw {@link EventLogMigrationError} unless degraded legacy mode is
 * enabled explicitly via `options.allowLegacyCorrupted` or
 * `ZORA_ALLOW_LEGACY_EVENT_LOG=1`.
 */
export function migrateEventLog(
  sqlite: Database,
  options?: { dbPath?: string; allowLegacyCorrupted?: boolean }
): EventLogMigrationResult {
  const columns = sqlite
    .query<{ name: string }, []>("PRAGMA table_info('event_log')")
    .all();
  const missingColumns = ["thread_id", "trace_id", "parent_event_id"].filter(
    (name) => !columns.some((column) => column.name === name)
  );
  const indexes = sqlite
    .query<{ name: string; unique: number }, []>("PRAGMA index_list('event_log')")
    .all();
  const hasUnique = indexes.some((idx) => idx.name === "uq_event_log_run_seq" && idx.unique === 1);
  if (hasUnique && !missingColumns.length && !indexes.some((idx) => idx.name === "idx_event_log_run_seq")) {
    return {
      alreadyMigrated: true,
      degradedLegacyMode: false,
      backupPath: null,
      inspection: inspectEventLog(sqlite)
    };
  }

  const inspection = inspectEventLog(sqlite);
  const dbPath = options?.dbPath ?? sqlite.filename;
  const backupPath = inspection.totalRows > 0 && dbPath && dbPath !== ":memory:"
    ? createBackup(sqlite, dbPath)
    : null;

  if (inspection.gaps.length > 0) {
    logger.warn("db", "Detected historical event_log sequence gaps; preserving without fabrication", {
      gapRunCount: inspection.gaps.length,
      backupPath,
      gaps: inspection.gaps
    });
  }

  const degradedLegacyMode = inspection.duplicates.length > 0 || inspection.invalidRows.length > 0;
  if (degradedLegacyMode) {
    const allowLegacy =
      options?.allowLegacyCorrupted ??
      process.env["ZORA_ALLOW_LEGACY_EVENT_LOG"] === "1";
    if (!allowLegacy) {
      const message =
        `Cannot enforce unique event_log(run_id, seq): found ` +
        `${inspection.duplicates.length} duplicate key(s) and ${inspection.invalidRows.length} invalid row(s). ` +
        `Backup: ${backupPath ?? "none (in-memory or empty)"}. ` +
        `Set ZORA_ALLOW_LEGACY_EVENT_LOG=1 to boot in degraded legacy mode without the unique index.`;
      logger.error("db", message, {
        backupPath,
        duplicateCount: inspection.duplicates.length,
        invalidRowCount: inspection.invalidRows.length
      });
      throw new EventLogMigrationError(message, {
        backupPath,
        duplicates: inspection.duplicates,
        invalidRows: inspection.invalidRows,
        gaps: inspection.gaps
      });
    }
  }

  sqlite.transaction(() => {
    for (const column of missingColumns) {
      sqlite.run(`ALTER TABLE event_log ADD COLUMN ${column} TEXT`);
    }
    if (degradedLegacyMode) {
      sqlite.run("CREATE INDEX IF NOT EXISTS idx_event_log_run_seq ON event_log(run_id, seq)");
    } else {
      sqlite.run("CREATE UNIQUE INDEX IF NOT EXISTS uq_event_log_run_seq ON event_log(run_id, seq)");
      sqlite.run("DROP INDEX IF EXISTS idx_event_log_run_seq");
    }
  })();

  if (degradedLegacyMode) {
    logger.warn(
      "db",
      "Booting event_log in degraded legacy mode; strict unique(run_id, seq) index was skipped",
      {
        backupPath,
        duplicateCount: inspection.duplicates.length,
        invalidRowCount: inspection.invalidRows.length
      }
    );
  }

  return { alreadyMigrated: false, degradedLegacyMode, backupPath, inspection };
}
