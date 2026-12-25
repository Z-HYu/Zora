import { migrateSkills } from "../skills/storage";
import { migrateEventLog } from "./eventLogMigration";
import { Database } from "bun:sqlite";
import { drizzle } from "drizzle-orm/bun-sqlite";
import * as schema from "./schema";
import { logger, migrateLegacyZoraData, zoraPaths } from "../host";
import path from "path";
import fs from "fs";

// Ensure all unified ~/.zora (app + users/<userId>) directories exist
for (const dir of [
  zoraPaths.home,
  zoraPaths.state,
  zoraPaths.log,
  zoraPaths.usersRoot,
  zoraPaths.userHome,
  zoraPaths.data,
  zoraPaths.skills,
  zoraPaths.artifacts,
  zoraPaths.captures
]) {
  if (!fs.existsSync(dir)) {
    fs.mkdirSync(dir, { recursive: true });
  }
}

// One-way non-destructive migration before opening SQLite so legacy zora.db is preserved
if (!process.env["ZORA_HOME"]?.trim()) {
  migrateLegacyZoraData(zoraPaths);
}

const dbPath = path.join(zoraPaths.data, "zora.db");
export const sqlite = new Database(dbPath);

// Initialize Drizzle ORM
const db = drizzle(sqlite, { schema });

// Initialize tables if they do not exist using native SQLite connection
export function initDatabase() {
  sqlite.run(`
    CREATE TABLE IF NOT EXISTS runs (
      id TEXT PRIMARY KEY,
      device_id TEXT NOT NULL,
      status TEXT NOT NULL,
      title TEXT,
      input_json TEXT NOT NULL,
      model_id TEXT,
      privacy_mode TEXT NOT NULL DEFAULT 'local_only',
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    );
  `);

  sqlite.run(`
    CREATE TABLE IF NOT EXISTS messages (
      id TEXT PRIMARY KEY,
      run_id TEXT NOT NULL,
      role TEXT NOT NULL,
      content_json TEXT NOT NULL,
      created_at INTEGER NOT NULL,
      FOREIGN KEY (run_id) REFERENCES runs(id)
    );
  `);

  sqlite.run(`
    CREATE TABLE IF NOT EXISTS tool_calls (
      id TEXT PRIMARY KEY,
      run_id TEXT NOT NULL,
      tool_name TEXT NOT NULL,
      input_json TEXT NOT NULL,
      output_json TEXT,
      risk TEXT NOT NULL,
      status TEXT NOT NULL,
      created_at INTEGER NOT NULL,
      completed_at INTEGER,
      FOREIGN KEY (run_id) REFERENCES runs(id)
    );
  `);

  sqlite.run(`
    CREATE TABLE IF NOT EXISTS approvals (
      id TEXT PRIMARY KEY,
      run_id TEXT NOT NULL,
      tool_call_id TEXT,
      summary TEXT NOT NULL,
      details_json TEXT NOT NULL,
      status TEXT NOT NULL,
      created_at INTEGER NOT NULL,
      resolved_at INTEGER,
      FOREIGN KEY (run_id) REFERENCES runs(id)
    );
  `);

  sqlite.run(`
    CREATE TABLE IF NOT EXISTS event_log (
      id TEXT PRIMARY KEY,
      run_id TEXT NOT NULL,
      thread_id TEXT,
      seq INTEGER NOT NULL,
      type TEXT NOT NULL,
      source TEXT NOT NULL,
      scope TEXT NOT NULL,
      trace_id TEXT,
      parent_event_id TEXT,
      payload_json TEXT NOT NULL,
      created_at INTEGER NOT NULL,
      FOREIGN KEY (run_id) REFERENCES runs(id)
    );
  `);

  sqlite.run(`
    CREATE TABLE IF NOT EXISTS audit_events (
      id TEXT PRIMARY KEY,
      run_id TEXT,
      actor_id TEXT,
      event_type TEXT NOT NULL,
      payload_json TEXT NOT NULL,
      created_at INTEGER NOT NULL
    );
  `);

  sqlite.run(`
    CREATE TABLE IF NOT EXISTS model_endpoints (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      endpoint TEXT NOT NULL,
      api_key TEXT NOT NULL,
      model_id TEXT NOT NULL,
      is_active INTEGER NOT NULL,
      created_at INTEGER NOT NULL
    );
  `);

  sqlite.run(`
    CREATE TABLE IF NOT EXISTS skills (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      version TEXT NOT NULL,
      description TEXT NOT NULL,
      path TEXT NOT NULL,
      enabled INTEGER NOT NULL,
      metadata_json TEXT NOT NULL,
      installed_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    );
  `);

  sqlite.run(`
    CREATE TABLE IF NOT EXISTS skill_activations (
      id TEXT PRIMARY KEY,
      skill_id TEXT NOT NULL,
      run_id TEXT NOT NULL,
      match_score INTEGER NOT NULL,
      reason TEXT,
      status TEXT NOT NULL,
      created_at INTEGER NOT NULL,
      completed_at INTEGER,
      FOREIGN KEY (run_id) REFERENCES runs(id)
    );
  `);

  sqlite.run(`
    CREATE TABLE IF NOT EXISTS run_summaries (
      id TEXT PRIMARY KEY,
      run_id TEXT NOT NULL,
      summary_json TEXT NOT NULL,
      compacted_up_to_message_id TEXT,
      message_count INTEGER NOT NULL,
      before_tokens INTEGER NOT NULL,
      after_tokens INTEGER NOT NULL,
      created_at INTEGER NOT NULL,
      FOREIGN KEY (run_id) REFERENCES runs(id)
    );
  `);
  sqlite.run(`
    CREATE INDEX IF NOT EXISTS idx_run_summaries_run ON run_summaries(run_id, created_at);
  `);
  // Avoid rescanning each child table once per reviewed conversation during bulk cleanup.
  sqlite.exec(`
    CREATE INDEX IF NOT EXISTS idx_messages_run ON messages(run_id, created_at);
    CREATE INDEX IF NOT EXISTS idx_tool_calls_run ON tool_calls(run_id);
    CREATE INDEX IF NOT EXISTS idx_approvals_run_status ON approvals(run_id, status);
    CREATE INDEX IF NOT EXISTS idx_skill_activations_run ON skill_activations(run_id);
  `);

  sqlite.run(`
    CREATE TABLE IF NOT EXISTS memories (
      id TEXT PRIMARY KEY,
      kind TEXT NOT NULL,
      source TEXT NOT NULL,
      scope TEXT NOT NULL DEFAULT 'device',
      content TEXT NOT NULL,
      summary TEXT,
      content_hash TEXT NOT NULL,
      metadata_json TEXT NOT NULL,
      privacy_class TEXT NOT NULL DEFAULT 'private',
      pinned INTEGER NOT NULL DEFAULT 0,
      confidence REAL NOT NULL DEFAULT 1.0,
      access_count INTEGER NOT NULL DEFAULT 0,
      score_boost REAL NOT NULL DEFAULT 0,
      ttl_ms INTEGER,
      expires_at INTEGER,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      deleted_at INTEGER
    );
  `);
  sqlite.run(`CREATE INDEX IF NOT EXISTS idx_memories_kind ON memories(kind);`);
  sqlite.run(`CREATE INDEX IF NOT EXISTS idx_memories_hash ON memories(kind, content_hash);`);
  sqlite.run(`CREATE INDEX IF NOT EXISTS idx_memories_expires ON memories(expires_at);`);

  sqlite.run(`
    CREATE VIRTUAL TABLE IF NOT EXISTS memories_fts USING fts5(
      memory_id UNINDEXED,
      tokens,
      tags,
      path
    );
  `);

  try {
    sqlite.run(`ALTER TABLE tool_calls ADD COLUMN skill_id TEXT`);
    logger.info("db", "Database migration: Added skill_id column to tool_calls.");
  } catch (e) {
    // Column might already exist, safe to ignore
  }

  try {
    sqlite.run(`ALTER TABLE runs ADD COLUMN model_id TEXT`);
  } catch {
    // Column already exists.
  }

  try {
    sqlite.run(`ALTER TABLE runs ADD COLUMN privacy_mode TEXT NOT NULL DEFAULT 'local_only'`);
  } catch {
    // Column already exists.
  }

  try {
    sqlite.run(`ALTER TABLE event_log ADD COLUMN trace_id TEXT`);
  } catch {
    // Column already exists.
  }

  try {
    sqlite.run(`ALTER TABLE event_log ADD COLUMN parent_event_id TEXT`);
  } catch {
    // Column already exists.
  }

  const modelEndpointMigrations = [
    `ALTER TABLE model_endpoints ADD COLUMN provider TEXT NOT NULL DEFAULT 'openai_compatible'`,
    `ALTER TABLE model_endpoints ADD COLUMN supports_thinking INTEGER NOT NULL DEFAULT 0`,
    `ALTER TABLE model_endpoints ADD COLUMN supports_disable_thinking INTEGER NOT NULL DEFAULT 0`,
    `ALTER TABLE model_endpoints ADD COLUMN thinking_control TEXT NOT NULL DEFAULT 'none'`,
    `ALTER TABLE model_endpoints ADD COLUMN thinking_off_value TEXT`,
    `ALTER TABLE model_endpoints ADD COLUMN default_thinking TEXT NOT NULL DEFAULT 'off'`,
    `ALTER TABLE model_endpoints ADD COLUMN context_window INTEGER`,
    `ALTER TABLE model_endpoints ADD COLUMN parameters_json TEXT NOT NULL DEFAULT '{}'`,
    `ALTER TABLE model_endpoints ADD COLUMN purpose TEXT NOT NULL DEFAULT 'chat'`
  ];
  for (const sql of modelEndpointMigrations) {
    try {
      sqlite.run(sql);
    } catch {
      // column exists
    }
  }

  migrateEventLog(sqlite, { dbPath });
  migrateSkills(sqlite);
  logger.info("db", "SQLite database initialized successfully.");
}

// Automatically initialize database tables on module import
initDatabase();

export default db;
