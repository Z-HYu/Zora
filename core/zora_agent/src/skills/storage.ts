import type { Database } from "bun:sqlite";

export function migrateSkills(db: Database) {
  db.transaction(() => {
    for (
      const [table, definitions] of Object.entries({
        skills: [
          "source TEXT",
          "digest TEXT",
          "issue TEXT",
          "auto INTEGER NOT NULL DEFAULT 1",
          "revision INTEGER NOT NULL DEFAULT 0",
          "origin TEXT",
        ],
        skill_activations: ["trace_id TEXT", "digest TEXT", "version TEXT", "selection TEXT"],
        tool_calls: ["skill_activation_id TEXT"],
      })
    ) {
      const columns = db.query<{ name: string }, []>("PRAGMA table_info(" + table + ")").all();
      for (const definition of definitions) {
        if (!columns.some((c) => c.name === definition.split(" ")[0])) {
          db.run("ALTER TABLE " + table + " ADD COLUMN " + definition);
        }
      }
    }
    db.exec(`
      CREATE TABLE IF NOT EXISTS skill_versions (
        skill_id TEXT NOT NULL, digest TEXT NOT NULL, version TEXT NOT NULL, path TEXT NOT NULL,
        metadata_json TEXT NOT NULL, installed_at INTEGER NOT NULL, PRIMARY KEY(skill_id,digest)
      );
      CREATE TABLE IF NOT EXISTS skill_imports (origin TEXT PRIMARY KEY);
      CREATE TABLE IF NOT EXISTS skill_commands (
        command_id TEXT PRIMARY KEY, fingerprint TEXT NOT NULL, result TEXT NOT NULL, created_at INTEGER NOT NULL
      );
    `);
  })();
}
