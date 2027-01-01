import { primaryMessage } from "../events/agui";
import { Database } from "bun:sqlite";
import { drizzle } from "drizzle-orm/bun-sqlite";
import * as schema from "./schema";
import { zoraPaths } from "../host";
import path from "path";
import fs from "fs";

for (const dir of [
  zoraPaths.state,
  zoraPaths.log,
  zoraPaths.data,
  zoraPaths.skills,
  zoraPaths.artifacts,
  zoraPaths.captures
]) {
  fs.mkdirSync(dir, { recursive: true });
}

/** The current user's SQLite connection. All writes enforce relational ownership. */
export const sqlite = new Database(path.join(zoraPaths.data, "zora.db"));
sqlite.exec("PRAGMA foreign_keys = ON");
const db = drizzle(sqlite, { schema });

/** Migrate object bodies once without rebuilding rows referenced by tools or summaries. */
function installMessageStorage() {
  if (!sqlite.query("SELECT 1 FROM pragma_table_info('messages') WHERE name = 'last_seq'").get()) {
    sqlite.exec(`
      ALTER TABLE messages ADD COLUMN last_seq INTEGER NOT NULL DEFAULT 0 CHECK(last_seq >= 0);
      ALTER TABLE messages ADD COLUMN frame_count INTEGER NOT NULL DEFAULT 0 CHECK(frame_count >= 0);
      ALTER TABLE messages ADD COLUMN updated_at INTEGER NOT NULL DEFAULT 0;
    `);
    const update = sqlite.prepare("UPDATE messages SET content_json = ?, updated_at = created_at WHERE id = ?");
    const legacy = sqlite.query<{ id: string; role: string; body: string }, []>(
      "SELECT id, role, content_json AS body FROM messages"
    );
    for (const row of legacy.iterate()) {
      const { frames, status, ...data } = JSON.parse(row.body);
      if (frames) data.text = frames.map((part: { delta: string }) => part.delta).join("");
      update.run(JSON.stringify([primaryMessage(row.id, row.role, data)]), row.id);
    }
  }
  sqlite.exec(`
    CREATE TABLE IF NOT EXISTS message_frames (
      run_id TEXT NOT NULL REFERENCES runs(id) ON DELETE CASCADE,
      seq INTEGER NOT NULL CHECK(typeof(seq) = 'integer' AND seq >= 1),
      message_id TEXT,
      frame_json TEXT NOT NULL CHECK(json_valid(frame_json) AND json_type(frame_json) = 'object'),
      PRIMARY KEY (run_id, seq),
      FOREIGN KEY (run_id, message_id) REFERENCES messages(run_id, id) ON DELETE CASCADE
    ) WITHOUT ROWID;
    CREATE INDEX IF NOT EXISTS idx_message_frames_owner ON message_frames(run_id, message_id, seq);
    CREATE TRIGGER IF NOT EXISTS validate_message_insert BEFORE INSERT ON messages
    WHEN NOT json_valid(NEW.content_json) OR json_type(NEW.content_json) != 'array'
    BEGIN SELECT RAISE(ABORT, 'INVALID_MESSAGE_ARRAY'); END;
    CREATE TRIGGER IF NOT EXISTS validate_message_update BEFORE UPDATE OF content_json ON messages
    WHEN NOT json_valid(NEW.content_json) OR json_type(NEW.content_json) != 'array'
    BEGIN SELECT RAISE(ABORT, 'INVALID_MESSAGE_ARRAY'); END;
  `);
}

/**
 * Installs the thread schema and deletion guards atomically. Only databases
 * predating run_seq have their conversation tables rebuilt from scratch.
 */
export function initDatabase() {
  sqlite.transaction(() => {
    const hasRunSeq = sqlite.query("SELECT 1 FROM pragma_table_info('runs') WHERE name = 'run_seq'").get();
    if (!hasRunSeq) sqlite.exec(`
      DROP TABLE IF EXISTS message_frames;
      DROP TABLE IF EXISTS approvals;
      DROP TABLE IF EXISTS tool_calls;
      DROP TABLE IF EXISTS skill_activations;
      DROP TABLE IF EXISTS event_log;
      DROP TABLE IF EXISTS run_summaries;
      DROP TABLE IF EXISTS thread_summaries;
      DROP TABLE IF EXISTS messages;
      DROP TABLE IF EXISTS runs;
      DROP TABLE IF EXISTS threads;

      CREATE TABLE threads (
        id TEXT PRIMARY KEY NOT NULL,
        title TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      );

      CREATE TABLE runs (
        id TEXT PRIMARY KEY NOT NULL,
        thread_id TEXT NOT NULL REFERENCES threads(id) ON DELETE CASCADE,
        run_seq INTEGER NOT NULL CHECK (typeof(run_seq) = 'integer' AND run_seq >= 1),
        device_id TEXT NOT NULL,
        status TEXT NOT NULL,
        input_json TEXT NOT NULL,
        model_id TEXT,
        max_tool_calls INTEGER,
        privacy_mode TEXT NOT NULL DEFAULT 'local_only',
        started_at INTEGER NOT NULL,
        completed_at INTEGER,
        updated_at INTEGER NOT NULL
      );
      CREATE UNIQUE INDEX uq_runs_thread_id ON runs(thread_id, id);
      CREATE UNIQUE INDEX uq_runs_thread_seq ON runs(thread_id, run_seq);
      CREATE UNIQUE INDEX uq_runs_active_thread ON runs(thread_id) WHERE ${schema.activeRunCondition};

      CREATE TABLE messages (
        id TEXT PRIMARY KEY NOT NULL,
        thread_id TEXT NOT NULL,
        run_id TEXT NOT NULL,
        role TEXT NOT NULL,
        content_json TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        FOREIGN KEY (thread_id, run_id) REFERENCES runs(thread_id, id) ON DELETE CASCADE
      );
      CREATE UNIQUE INDEX uq_messages_run_id ON messages(run_id, id);
      CREATE UNIQUE INDEX uq_messages_thread_id ON messages(thread_id, id);
      CREATE INDEX idx_messages_thread ON messages(thread_id);

      CREATE TABLE event_log (
        id TEXT PRIMARY KEY NOT NULL,
        thread_id TEXT NOT NULL,
        run_id TEXT NOT NULL,
        seq INTEGER NOT NULL CHECK (typeof(seq) = 'integer' AND seq >= 1),
        type TEXT NOT NULL,
        source TEXT NOT NULL,
        scope TEXT NOT NULL,
        trace_id TEXT,
        parent_event_id TEXT,
        payload_json TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        FOREIGN KEY (thread_id, run_id) REFERENCES runs(thread_id, id) ON DELETE CASCADE
      );
      CREATE UNIQUE INDEX uq_event_log_run_seq ON event_log(run_id, seq);

      CREATE TABLE tool_calls (
        id TEXT PRIMARY KEY NOT NULL,
        run_id TEXT NOT NULL,
        message_id TEXT NOT NULL,
        call_index INTEGER NOT NULL DEFAULT 0,
        tool_name TEXT NOT NULL,
        input_json TEXT NOT NULL,
        output_json TEXT,
        native_call_json TEXT,
        risk TEXT NOT NULL,
        status TEXT NOT NULL,
        skill_id TEXT,
        skill_activation_id TEXT,
        created_at INTEGER NOT NULL,
        completed_at INTEGER,
        FOREIGN KEY (run_id, message_id) REFERENCES messages(run_id, id) ON DELETE CASCADE
      );
      CREATE UNIQUE INDEX uq_tool_calls_run_id ON tool_calls(run_id, id);
      CREATE INDEX idx_tool_calls_message ON tool_calls(run_id, message_id);

      CREATE TABLE approvals (
        id TEXT PRIMARY KEY NOT NULL,
        run_id TEXT NOT NULL,
        tool_call_id TEXT NOT NULL,
        summary TEXT NOT NULL,
        details_json TEXT NOT NULL,
        status TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        resolved_at INTEGER,
        FOREIGN KEY (run_id, tool_call_id) REFERENCES tool_calls(run_id, id) ON DELETE CASCADE
      );
      CREATE INDEX idx_approvals_run_status ON approvals(run_id, status);

      CREATE TABLE thread_summaries (
        id TEXT PRIMARY KEY NOT NULL,
        thread_id TEXT NOT NULL REFERENCES threads(id) ON DELETE CASCADE,
        compacted_up_to_message_id TEXT,
        summary TEXT NOT NULL,
        message_count INTEGER NOT NULL,
        before_tokens INTEGER NOT NULL,
        after_tokens INTEGER NOT NULL,
        created_at INTEGER NOT NULL,
        FOREIGN KEY (thread_id, compacted_up_to_message_id)
          REFERENCES messages(thread_id, id) ON DELETE CASCADE
      );
      CREATE INDEX idx_thread_summaries_thread ON thread_summaries(thread_id, created_at);

      CREATE TABLE skill_activations (
        id TEXT PRIMARY KEY NOT NULL,
        skill_id TEXT NOT NULL,
        run_id TEXT NOT NULL REFERENCES runs(id) ON DELETE CASCADE,
        trace_id TEXT,
        digest TEXT,
        version TEXT,
        selection TEXT,
        match_score INTEGER NOT NULL,
        reason TEXT,
        status TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        completed_at INTEGER
      );
      CREATE INDEX idx_skill_activations_run ON skill_activations(run_id);

      CREATE TABLE IF NOT EXISTS audit_events (
        id TEXT PRIMARY KEY,
        run_id TEXT,
        actor_id TEXT,
        event_type TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        created_at INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS model_endpoints (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        endpoint TEXT NOT NULL,
        api_key TEXT NOT NULL,
        model_id TEXT NOT NULL,
        purpose TEXT NOT NULL DEFAULT 'chat',
        is_active INTEGER NOT NULL,
        created_at INTEGER NOT NULL,
        provider TEXT NOT NULL DEFAULT 'openai_compatible',
        supports_thinking INTEGER NOT NULL DEFAULT 0,
        supports_disable_thinking INTEGER NOT NULL DEFAULT 0,
        thinking_control TEXT NOT NULL DEFAULT 'none',
        thinking_off_value TEXT,
        default_thinking TEXT NOT NULL DEFAULT 'off',
        parameters_json TEXT NOT NULL DEFAULT '{}',
        context_window INTEGER
      );

      CREATE TABLE IF NOT EXISTS skills (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        version TEXT NOT NULL,
        description TEXT NOT NULL,
        path TEXT NOT NULL,
        enabled INTEGER NOT NULL,
        source TEXT,
        origin TEXT,
        digest TEXT,
        issue TEXT,
        auto INTEGER NOT NULL DEFAULT 1,
        revision INTEGER NOT NULL DEFAULT 0,
        metadata_json TEXT NOT NULL,
        installed_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      );
      CREATE TABLE IF NOT EXISTS skill_versions (
        skill_id TEXT NOT NULL, digest TEXT NOT NULL, version TEXT NOT NULL, path TEXT NOT NULL,
        metadata_json TEXT NOT NULL, installed_at INTEGER NOT NULL, PRIMARY KEY(skill_id,digest)
      );
      CREATE TABLE IF NOT EXISTS skill_imports (origin TEXT PRIMARY KEY);
      CREATE TABLE IF NOT EXISTS skill_commands (
        command_id TEXT PRIMARY KEY, fingerprint TEXT NOT NULL, result TEXT NOT NULL, created_at INTEGER NOT NULL
      );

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
      CREATE INDEX IF NOT EXISTS idx_memories_kind ON memories(kind);
      CREATE INDEX IF NOT EXISTS idx_memories_hash ON memories(kind, content_hash);
      CREATE INDEX IF NOT EXISTS idx_memories_expires ON memories(expires_at);
      CREATE VIRTUAL TABLE IF NOT EXISTS memories_fts USING fts5(
        memory_id UNINDEXED, tokens, tags, path
      );
    `);

    const runColumns = sqlite.query<{ name: string }, []>('PRAGMA table_info(runs)').all();
    if (!runColumns.some((column) => column.name === 'locale')) {
      sqlite.exec("ALTER TABLE runs ADD COLUMN locale TEXT NOT NULL DEFAULT 'zh'");
    }
    if (!runColumns.some((column) => column.name === 'max_tool_calls')) {
      sqlite.exec('ALTER TABLE runs ADD COLUMN max_tool_calls INTEGER');
    }
    const toolColumns = sqlite.query<{ name: string }, []>('PRAGMA table_info(tool_calls)').all();
    if (toolColumns.length && !toolColumns.some((column) => column.name === 'native_call_json')) {
      sqlite.exec('ALTER TABLE tool_calls ADD COLUMN native_call_json TEXT');
    }
    if (toolColumns.length && !toolColumns.some((column) => column.name === 'call_index')) {
      sqlite.exec('ALTER TABLE tool_calls ADD COLUMN call_index INTEGER NOT NULL DEFAULT 0');
    }
    if (sqlite.query("SELECT 1 FROM pragma_table_info('messages')").get()) installMessageStorage();

    // Install on existing databases too. Deleting a thread and retiring its
    // ID must commit or roll back together, including bulk history cleanup.
    sqlite.exec(`
      CREATE TABLE IF NOT EXISTS deleted_threads (
        id TEXT PRIMARY KEY NOT NULL
      ) WITHOUT ROWID;
      CREATE TRIGGER IF NOT EXISTS remember_thread_deletion AFTER DELETE ON threads
      BEGIN
        INSERT INTO deleted_threads (id) VALUES (OLD.id);
      END;
      CREATE TRIGGER IF NOT EXISTS reject_deleted_thread BEFORE INSERT ON threads
      WHEN EXISTS (SELECT 1 FROM deleted_threads WHERE id = NEW.id)
      BEGIN
        SELECT RAISE(ABORT, 'THREAD_DELETED');
      END;
    `);
  }).immediate();
}

initDatabase();

export default db;
