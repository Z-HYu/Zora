import fs from "node:fs";
import os from "node:os";
import path from "node:path";

// Only the preload that created this directory owns it. An inherited environment
// variable alone must never authorize clearing an already-open database.
let ownedHome: string | undefined;

export function createTestHome(): string {
  if (ownedHome) return ownedHome;
  const home = fs.mkdtempSync(path.join(os.tmpdir(), "zora-bun-test-"));
  ownedHome = home;
  process.once("exit", () => {
    fs.rmSync(home, { recursive: true, force: true });
  });
  return home;
}

export function assertTestDatabase(filename: string): void {
  if (!ownedHome || path.resolve(filename) !==
    path.join(ownedHome, "users", "default", "data", "zora.db")) {
    throw new Error("Refusing to clear a database outside the isolated test home");
  }
}
