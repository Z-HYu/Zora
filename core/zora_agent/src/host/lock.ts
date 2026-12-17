import fs from "fs";
import path from "path";
import { zoraPaths } from "./paths";
import { getListenHostname, getListenPort } from "./listen";

export interface AgentLock {
  pid: number;
  port: number;
  hostname: string;
  url: string;
  startedAt: number;
}

export function lockFilePath(): string {
  return path.join(zoraPaths.state, "agent.lock");
}

export function lockUrl(hostname: string, port: number): string {
  const host = hostname === "0.0.0.0" ? "127.0.0.1" : hostname;
  return `ws://${host}:${port}`;
}

export function isPidAlive(pid: number): boolean {
  if (!Number.isInteger(pid) || pid <= 0) return false;
  try {
    process.kill(pid, 0);
    return true;
  } catch {
    return false;
  }
}

export function readAgentLock(filePath = lockFilePath()): AgentLock | null {
  try {
    if (!fs.existsSync(filePath)) return null;
    const raw = fs.readFileSync(filePath, "utf8");
    const parsed = JSON.parse(raw) as Partial<AgentLock>;
    if (
      typeof parsed.pid !== "number" ||
      typeof parsed.port !== "number" ||
      typeof parsed.hostname !== "string" ||
      typeof parsed.url !== "string"
    ) {
      return null;
    }
    return {
      pid: parsed.pid,
      port: parsed.port,
      hostname: parsed.hostname,
      url: parsed.url,
      startedAt: typeof parsed.startedAt === "number" ? parsed.startedAt : 0
    };
  } catch {
    return null;
  }
}

export function writeAgentLock(
  lock: AgentLock,
  filePath = lockFilePath()
): void {
  fs.mkdirSync(path.dirname(filePath), { recursive: true });
  fs.writeFileSync(filePath, JSON.stringify(lock, null, 2), "utf8");
}

export function removeAgentLockIfOwner(
  pid = process.pid,
  filePath = lockFilePath()
): void {
  const existing = readAgentLock(filePath);
  if (!existing || existing.pid !== pid) return;
  try {
    fs.unlinkSync(filePath);
  } catch {
    // ignore
  }
}

/** Refuse to start if another live agent already holds the lock. */
export function assertLockAvailable(
  filePath = lockFilePath(),
  options?: { ignoreSelf?: boolean }
): AgentLock | null {
  const existing = readAgentLock(filePath);
  if (!existing) return null;
  if (options?.ignoreSelf && existing.pid === process.pid) {
    return null;
  }
  if (isPidAlive(existing.pid)) {
    return existing;
  }
  try {
    fs.unlinkSync(filePath);
  } catch {
    // ignore
  }
  return null;
}

export function currentLock(): AgentLock {
  const hostname = getListenHostname();
  const port = getListenPort();
  return {
    pid: process.pid,
    port,
    hostname,
    url: lockUrl(hostname, port),
    startedAt: Date.now()
  };
}
