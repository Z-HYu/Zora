import { Database } from "bun:sqlite";
import { drizzle } from "drizzle-orm/bun-sqlite";
import * as schema from "./schema";
import { zoraPaths } from "../host";
import path from "path";
import fs from "fs";

// Ensure all standard system directories exist
if (!fs.existsSync(zoraPaths.data)) {
  fs.mkdirSync(zoraPaths.data, { recursive: true });
}
if (!fs.existsSync(zoraPaths.log)) {
  fs.mkdirSync(zoraPaths.log, { recursive: true });
}
if (!fs.existsSync(zoraPaths.cache)) {
  fs.mkdirSync(zoraPaths.cache, { recursive: true });
}

const dbPath = path.join(zoraPaths.data, "zora.db");
const sqlite = new Database(dbPath);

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
    CREATE INDEX IF NOT EXISTS idx_event_log_run_seq ON event_log(run_id, seq);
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

  try {
    sqlite.run(`ALTER TABLE tool_calls ADD COLUMN skill_id TEXT`);
    console.log("Database migration: Added skill_id column to tool_calls.");
  } catch (e) {
    // Column might already exist, safe to ignore
  }

  try {
    sqlite.run(`ALTER TABLE runs ADD COLUMN model_id TEXT`);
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
    `ALTER TABLE model_endpoints ADD COLUMN default_thinking TEXT NOT NULL DEFAULT 'off'`
  ];
  for (const sql of modelEndpointMigrations) {
    try {
      sqlite.run(sql);
    } catch {
      // column exists
    }
  }

  console.log("SQLite database initialized successfully.");
}

// Automatically initialize database tables on module import
initDatabase();

export default db;
