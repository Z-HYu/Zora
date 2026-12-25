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
 * A rejected migration leaves the database unchanged. For non-empty file-backed
 * logs, {@link backupPath} may refer to a verified snapshot from a prior attempt.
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

function isValidBackup(file: string): boolean {
  try {
    const backup = new Database(file, { readonly: true });
    try {
      // An empty SQLite file can pass integrity_check without containing event_log.
      if (!backup.query("SELECT 1 FROM event_log LIMIT 1").get()) return false;
      const checks = backup.query<{ integrity_check: string }, []>("PRAGMA integrity_check").all();
      return checks.length === 1 && checks[0]?.integrity_check === "ok";
    } finally {
      backup.close();
    }
  } catch {
    return false;
  }
}

function ensureBackup(sqlite: Database, dbPath: string, willChangeSchema: boolean): string {
  const backupPath = `${dbPath}.pre-replay-v2.bak`;
  // Only read-only retries can keep an earlier recovery point. Before DDL we
  // always need a fresh snapshot including any commits made in degraded mode.
  if (!willChangeSchema && isValidBackup(backupPath)) return backupPath;

  const tempDir = fs.mkdtempSync(`${backupPath}.tmp-`);
  const snapshot = path.join(tempDir, "snapshot.db");
  try {
    sqlite.run("VACUUM INTO ?", [snapshot]);
    if (!isValidBackup(snapshot)) {
      throw new Error("SQLite integrity check failed for event_log backup");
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
 * A non-empty file-backed event log has one recovery point at
 * `<dbPath>.pre-replay-v2.bak`. Schema changes atomically refresh it after
 * validation. Read-only retries may return the earlier verified snapshot.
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
  const hasLegacyIndex = indexes.some((idx) => idx.name === "idx_event_log_run_seq");
  const hasUnique = indexes.some((idx) => idx.name === "uq_event_log_run_seq" && idx.unique === 1);
  if (hasUnique && !missingColumns.length && !hasLegacyIndex) {
    return {
      alreadyMigrated: true,
      degradedLegacyMode: false,
      backupPath: null,
      inspection: inspectEventLog(sqlite)
    };
  }

  const inspection = inspectEventLog(sqlite);
  const degradedLegacyMode = inspection.duplicates.length > 0 || inspection.invalidRows.length > 0;
  const allowLegacy = options?.allowLegacyCorrupted ??
    process.env["ZORA_ALLOW_LEGACY_EVENT_LOG"] === "1";
  const willChangeSchema = !degradedLegacyMode ||
    (allowLegacy && (missingColumns.length > 0 || !hasLegacyIndex));
  const dbPath = options?.dbPath ?? sqlite.filename;
  const backupPath = inspection.totalRows > 0 && dbPath && dbPath !== ":memory:"
    ? ensureBackup(sqlite, dbPath, willChangeSchema)
    : null;

  if (inspection.gaps.length > 0) {
    logger.warn("db", "Detected historical event_log sequence gaps; preserving without fabrication", {
      gapRunCount: inspection.gaps.length,
      backupPath,
      gaps: inspection.gaps
    });
  }

  if (degradedLegacyMode && !allowLegacy) {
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

  if (willChangeSchema) {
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
  }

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
