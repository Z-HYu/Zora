import { afterEach, describe, expect, test } from "bun:test";
import fs from "fs";
import os from "os";
import path from "path";
import {
  assertLockAvailable,
  isPidAlive,
  lockUrl,
  readAgentLock,
  removeAgentLockIfOwner,
  writeAgentLock,
  type AgentLock
} from "../src/host";

describe("agent lock file", () => {
  let tmp: string;

  afterEach(() => {
    if (tmp && fs.existsSync(tmp)) {
      fs.rmSync(tmp, { recursive: true, force: true });
    }
  });

  function lockPath(): string {
    tmp = fs.mkdtempSync(path.join(os.tmpdir(), "zora-lock-"));
    return path.join(tmp, "agent.lock");
  }

  function sample(overrides: Partial<AgentLock> = {}): AgentLock {
    return {
      pid: process.pid,
      port: 8080,
      hostname: "127.0.0.1",
      url: "ws://127.0.0.1:8080",
      startedAt: Date.now(),
      ...overrides
    };
  }

  test("round-trips lock json", () => {
    const file = lockPath();
    const lock = sample();
    writeAgentLock(lock, file);
    expect(readAgentLock(file)).toEqual(lock);
  });

  test("lockUrl maps wildcard bind to loopback", () => {
    expect(lockUrl("0.0.0.0", 8080)).toBe("ws://127.0.0.1:8080");
    expect(lockUrl("127.0.0.1", 9000)).toBe("ws://127.0.0.1:9000");
  });

  test("isPidAlive reports the current process", () => {
    expect(isPidAlive(process.pid)).toBe(true);
    expect(isPidAlive(-1)).toBe(false);
  });

  test("stale lock (dead pid) is cleared", () => {
    const file = lockPath();
    writeAgentLock(sample({ pid: 1 }), file);
    // pid 1 may be alive on Unix (init/launchd). Use a high unused pid.
    writeAgentLock(sample({ pid: 2147483646 }), file);
    expect(assertLockAvailable(file)).toBeNull();
    expect(fs.existsSync(file)).toBe(false);
  });

  test("live lock is returned and kept", () => {
    const file = lockPath();
    const lock = sample();
    writeAgentLock(lock, file);
    const existing = assertLockAvailable(file);
    expect(existing?.pid).toBe(process.pid);
    expect(fs.existsSync(file)).toBe(true);
  });

  test("ignoreSelf allows same-PID watch reload while still blocking other live PIDs", async () => {
    const file = lockPath();
    writeAgentLock(sample({ pid: process.pid }), file);
    expect(assertLockAvailable(file, { ignoreSelf: true })).toBeNull();

    const other = Bun.spawn(["sleep", "5"]);
    try {
      writeAgentLock(sample({ pid: other.pid }), file);
      expect(assertLockAvailable(file, { ignoreSelf: true })?.pid).toBe(other.pid);
    } finally {
      other.kill();
      await other.exited;
    }
  });

  test("removeAgentLockIfOwner only deletes own lock", () => {
    const file = lockPath();
    writeAgentLock(sample({ pid: process.pid + 1 }), file);
    removeAgentLockIfOwner(process.pid, file);
    expect(fs.existsSync(file)).toBe(true);
    writeAgentLock(sample({ pid: process.pid }), file);
    removeAgentLockIfOwner(process.pid, file);
    expect(fs.existsSync(file)).toBe(false);
  });
});
