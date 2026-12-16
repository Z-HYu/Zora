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
