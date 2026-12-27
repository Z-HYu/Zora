import fs from "fs";
import path from "path";
import { getIdentityDir } from "./identity";

interface ReplayEntry {
  actorId: string;
  commandId: string;
  expiresAt: number;
  response: Record<string, unknown>;
}

const seen = new Map<string, ReplayEntry>();
let loaded = false;

function keyOf(actorId: string, commandId: string): string {
  return `${actorId}\n${commandId}`;
}

function replayPath(): string {
  return path.join(getIdentityDir(), "command-replay.json");
}

function prune(now = Date.now()): void {
  for (const [key, entry] of seen) {
    // Keep past expiry so retries still get the original result.
    // Drop a day after expiry to bound the file.
    if (now > entry.expiresAt + 24 * 60 * 60 * 1000) seen.delete(key);
  }
}

function load(): void {
  if (loaded) return;
  loaded = true;
  try {
    const file = replayPath();
    if (!fs.existsSync(file)) return;
    const parsed = JSON.parse(fs.readFileSync(file, "utf8"));
    if (!Array.isArray(parsed)) return;
    for (const row of parsed) {
      if (!row || typeof row.commandId !== "string") continue;
      seen.set(keyOf(String(row.actorId), row.commandId), row as ReplayEntry);
    }
    prune();
  } catch {
    seen.clear();
  }
}

function save(): void {
  prune();
  const file = replayPath();
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(
    file,
    JSON.stringify([...seen.values()], null, 2),
    "utf8"
  );
}

export function resetReplayState(): void {
  seen.clear();
  loaded = false;
}

export function recallCommand(
  actorId: string,
  commandId: string
): Record<string, unknown> | null {
  load();
  return seen.get(keyOf(actorId, commandId))?.response ?? null;
}

export function rememberCommand(
  actorId: string,
  commandId: string,
  expiresAt: number,
  response: Record<string, unknown>
): void {
  load();
  seen.set(keyOf(actorId, commandId), {
    actorId,
    commandId,
    expiresAt,
    response
  });
  save();
}
