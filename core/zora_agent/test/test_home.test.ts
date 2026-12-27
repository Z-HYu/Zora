import { expect, test } from "bun:test";
import path from "node:path";
import fs from "node:fs";
import { Database } from "bun:sqlite";
import { sqlite } from "../src/database/db";
import { assertTestDatabase } from "../src/database/testHome";

const agent = path.resolve(import.meta.dir, "..");

test("R3-1 both Bun entry points isolate the caller's existing database", () => {
  assertTestDatabase(sqlite.filename);
  const userHome = fs.mkdtempSync(path.join(process.env["ZORA_HOME"]!, "caller-"));
  const env = { ...process.env, ZORA_HOME: userHome, ZORA_USER: "default" };
  const seed = Bun.spawnSync([process.execPath, "-e", `
    import { memoryStore } from "./src/memory/store";
    memoryStore.write({kind:"fact",content:"sentinel for database isolation"});
  `], { cwd: agent, env });
  expect(seed.exitCode).toBe(0);
  for (const cwd of [agent, path.resolve(agent, "../..")]) {
    const file = path.relative(cwd, path.join(import.meta.dir, "context_memory.test.ts"));
    const proc = Bun.spawnSync([process.execPath, "test", "./" + file, "-t", "CR-1 "], { cwd, env });
    expect(proc.exitCode).toBe(0);
    expect(proc.stderr.toString()).toContain("1 pass");
  }
  const db = new Database(path.join(userHome, "users/default/data/zora.db"), { readonly: true });
  try {
    expect(db.query("SELECT content FROM memories").all()).toEqual([
      { content: "sentinel for database isolation" }
    ]);
  } finally {
    db.close();
  }
});

test("R3-2 a non-preloaded process cannot clear a database even under a temporary home", () => {
  assertTestDatabase(sqlite.filename);
  const proc = Bun.spawnSync([process.execPath, "-e", `
    import { memoryStore } from "./src/memory/store";
    try { memoryStore.clearAllForTests(); } catch (err) {
      if (err.message.includes("Refusing to clear")) process.exit(0);
      throw err;
    }
    process.exit(1);
  `], { cwd: agent, env: { ...process.env, ZORA_HOME: path.join(process.env["ZORA_HOME"]!, "not-owned") } });
  expect(proc.exitCode).toBe(0);
});

test("an existing run_seq database remembers deleted IDs across restarts", () => {
  assertTestDatabase(sqlite.filename);
  const home = fs.mkdtempSync(path.join(process.env["ZORA_HOME"]!, "thread-deletion-"));
  const data = path.join(home, "users", "default", "data");
  fs.mkdirSync(data, { recursive: true });
  const db = new Database(path.join(data, "zora.db"));
  db.exec(`
    CREATE TABLE threads (id TEXT PRIMARY KEY, title TEXT);
    CREATE TABLE runs (id TEXT PRIMARY KEY, run_seq INTEGER);
    INSERT INTO runs VALUES ('legacy', 1);
    INSERT INTO threads VALUES ('old', 'private title'), ('kept', 'other');
  `);
  db.close();
  const start = (code: string) => Bun.spawnSync([process.execPath, "-e",
    'import { sqlite } from "./src/database/db";' + code
  ], { cwd: agent, env: { ...process.env, ZORA_HOME: home, ZORA_USER: "default" } });
  expect(start(`sqlite.run("DELETE FROM threads WHERE id = 'old'")`).exitCode).toBe(0);
  const reopened = start(`
    console.log(JSON.stringify({
      runs: sqlite.query("SELECT id, locale FROM runs").all(),
      deleted: sqlite.query("SELECT * FROM deleted_threads").all(),
      remaining: sqlite.query("SELECT id FROM threads").all()
    }));
    sqlite.run("INSERT INTO threads VALUES ('old', 'late')");
  `);
  expect(JSON.parse(reopened.stdout.toString())).toEqual({
    runs: [{ id: "legacy", locale: "zh" }],
    deleted: [{ id: "old" }], remaining: [{ id: "kept" }]
  });
  expect(reopened.exitCode).not.toBe(0);
  expect(reopened.stderr.toString()).toContain("THREAD_DELETED");
});

test.each(["pre-thread", "pre-run_seq"])("opening a %s database rebuilds conversation tables only once", version => {
  assertTestDatabase(sqlite.filename);
  const home = fs.mkdtempSync(path.join(process.env["ZORA_HOME"]!, "rebuild-"));
  const data = path.join(home, "users", "default", "data");
  fs.mkdirSync(data, { recursive: true });
  const filename = path.join(data, "zora.db");
  const old = new Database(filename);
  old.exec(version === "pre-thread" ? `
    CREATE TABLE runs (id TEXT PRIMARY KEY, title TEXT);
    CREATE TABLE messages (id TEXT PRIMARY KEY, run_id TEXT REFERENCES runs(id));
    CREATE TABLE run_summaries (run_id TEXT REFERENCES runs(id));
    INSERT INTO runs VALUES ('old', 'discard');
    INSERT INTO messages VALUES ('msg', 'old');
    INSERT INTO run_summaries VALUES ('old');
  ` : `
    CREATE TABLE threads (id TEXT PRIMARY KEY);
    CREATE TABLE runs (id TEXT PRIMARY KEY, thread_id TEXT REFERENCES threads(id));
    CREATE TABLE messages (id TEXT PRIMARY KEY, run_id TEXT REFERENCES runs(id));
    CREATE TABLE thread_summaries (thread_id TEXT REFERENCES threads(id), boundary TEXT REFERENCES messages(id));
    INSERT INTO threads VALUES ('old');
    INSERT INTO runs VALUES ('run', 'old');
    INSERT INTO messages VALUES ('msg', 'run');
    INSERT INTO thread_summaries VALUES ('old', 'msg');
  `);
  old.close();

  const env = { ...process.env, ZORA_HOME: home, ZORA_USER: "default" };
  const start = (code: string) => Bun.spawnSync([process.execPath, "-e",
    'import { sqlite } from "./src/database/db";' + code
  ], { cwd: agent, env });

  const threadId = crypto.randomUUID();
  expect(start(`sqlite.run("INSERT INTO threads VALUES (?, 'new', 1, 1)", ["${threadId}"])`).exitCode).toBe(0);
  expect(start("sqlite.close()").exitCode).toBe(0);
  const db = new Database(filename, { readonly: true });
  try {
    expect(db.query("SELECT id FROM threads").all()).toEqual([{ id: threadId }]);
    expect(db.query("SELECT thread_id, run_seq FROM runs").all()).toEqual([]);
    expect(db.query("SELECT name FROM sqlite_schema WHERE name = 'run_summaries'").all()).toEqual([]);
  } finally {
    db.close();
  }
});
