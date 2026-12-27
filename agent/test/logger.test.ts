import { afterEach, beforeEach, describe, expect, test } from "bun:test";
import fs from "fs";
import os from "os";
import path from "path";
import { createLogger } from "../src/host/logger";

describe("FileLogger", () => {
  let tmpDir: string;

  beforeEach(() => {
    tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "zora-logger-"));
  });

  afterEach(() => {
    if (fs.existsSync(tmpDir)) {
      fs.rmSync(tmpDir, { recursive: true, force: true });
    }
  });

  test("writes JSONL records and redacts sensitive secrets", () => {
    const fixed = new Date("2026-12-16T12:00:00.000Z");
    const log = createLogger({
      dir: tmpDir,
      consoleEcho: false,
      now: () => fixed
    });

    log.info("auth", "Loaded token sk-SecretKey1234567890", {
      apiKey: "super-secret-value",
      model: "gemini-2.5-pro"
    });

    const filePath = log.currentFilePath(fixed);
    expect(fs.existsSync(filePath)).toBe(true);
    const lines = fs.readFileSync(filePath, "utf8").trim().split("\n");
    expect(lines.length).toBe(1);

    const parsed = JSON.parse(lines[0]!) as Record<string, unknown>;
    expect(parsed["level"]).toBe("info");
    expect(parsed["module"]).toBe("auth");
    expect(parsed["msg"]).toBe("Loaded token [REDACTED]");
    const data = parsed["data"] as Record<string, unknown>;
    expect(data["apiKey"]).toBe("[REDACTED]");
    expect(data["model"]).toBe("gemini-2.5-pro");
  });

  test("rotates file when size exceeds maxBytes and prunes expired logs", () => {
    const today = new Date("2026-12-16T12:00:00.000Z");
    const oldLog = path.join(tmpDir, "agent-2026-12-01.log");
    fs.writeFileSync(oldLog, "{\"ts\":\"old\"}\n", "utf8");
    const tenDaysAgo = (today.getTime() - 10 * 24 * 60 * 60 * 1000) / 1000;
    fs.utimesSync(oldLog, tenDaysAgo, tenDaysAgo);

    const log = createLogger({
      dir: tmpDir,
      maxBytes: 180,
      maxAgeDays: 7,
      consoleEcho: false,
      now: () => today
    });

    log.info("runner", "first entry with some padding payload", { step: 1 });
    log.info("runner", "second entry exceeding 180 bytes threshold to trigger rotation", { step: 2 });
    log.info("runner", "third entry in fresh active file", { step: 3 });

    const files = fs.readdirSync(tmpDir).sort();
    expect(files.includes("agent-2026-12-01.log")).toBe(false);
    expect(files.some((f) => f === "agent-2026-12-16.log")).toBe(true);
    expect(files.some((f) => f.startsWith("agent-2026-12-16."))).toBe(true);
  });
});
