import { withLocale } from "../src/i18n/locale";
import { afterEach, beforeEach, describe, expect, test } from "bun:test";
import fs from "fs";
import os from "os";
import path from "path";
import { getWorkspaceRoot, setWorkspaceRoot } from "../src/host";
import { policyEngine } from "../src/policies/engine";
import { toolRegistry } from "../src/tools/registry";

describe("Tool Registry & Execution Tests", () => {
  let tmp: string;

  beforeEach(() => {
    tmp = fs.mkdtempSync(path.join(os.tmpdir(), "zora-tools-"));
    setWorkspaceRoot(tmp);
  });

  afterEach(() => {
    setWorkspaceRoot(null);
    if (fs.existsSync(tmp)) {
      fs.rmSync(tmp, { recursive: true, force: true });
    }
  });

  test("toolRegistry lists all registered tools", () => {
    const tools = toolRegistry.listTools();
    const names = tools.map((t) => t.name);
    expect(names).toEqual(expect.arrayContaining([
      "file_read", "file_write", "shell_run", "screen_capture", "image_generate",
      "memory_search", "memory_write", "memory_delete",
      "zora_status", "zora_history_preview", "zora_history_delete",
    ]));
    for (const name of names) expect(name).toMatch(/^[a-z][a-z0-9]*(_[a-z0-9]+)*$/);
  });

  test("rejects dotted names at registration", () => {
    const read = toolRegistry.getTool("file_read")!;
    expect(() => toolRegistry.register({ ...read, name: "file.read" })).toThrow("snake_case");
    expect(toolRegistry.getTool("file.read")).toBeUndefined();
  });

  test("file_read and file_write within workspace constraints", async () => {
    const testFile = "test_artifact_temp.txt";
    const writeTool = toolRegistry.getTool("file_write");
    const readTool = toolRegistry.getTool("file_read");

    expect(writeTool).toBeDefined();
    expect(readTool).toBeDefined();

    const writeRes = await writeTool!.execute({
      path: testFile,
      content: "Zora Safety Verification"
    });
    expect(writeRes).toEqual({ success: true, path: testFile });

    const readRes = await readTool!.execute({ path: testFile });
    expect(readRes.content).toBe("Zora Safety Verification");

    const absolutePath = path.join(getWorkspaceRoot(), testFile);
    expect(fs.existsSync(absolutePath)).toBe(true);
  });

  test("file_read security boundary traversal violation", async () => {
    const readTool = toolRegistry.getTool("file_read");
    expect(readTool).toBeDefined();

    await expect(withLocale("zh", () => readTool!.execute({ path: "../outside_file.txt" }))).rejects.toThrow(
      "超出工作区范围"
    );

    await expect(withLocale("en", () => readTool!.execute({ path: "/etc/passwd" }))).rejects.toThrow(
      "Security Violation"
    );
  });

  test("shell_run subprocess spawning", async () => {
    const shellTool = toolRegistry.getTool("shell_run");
    expect(shellTool).toBeDefined();

    const res = await shellTool!.execute({ command: "echo 'Zora Shell Spawner'" });
    expect(res.exitCode).toBe(0);
    expect(res.stdout).toContain("Zora Shell Spawner");
  });

  test("policyEngine risk classification evaluations", () => {
    expect(policyEngine.evaluate("shell_run", "high", "local")).toBe(
      "requires_approval"
    );
    expect(policyEngine.evaluate("shell_run", "high", "cloud")).toBe(
      "requires_approval"
    );

    expect(policyEngine.evaluate("file_write", "medium", "local_only")).toBe(
      "approved"
    );
    expect(policyEngine.evaluate("file_write", "medium", "local")).toBe(
      "approved"
    );
    expect(policyEngine.evaluate("file_write", "medium", "cloud")).toBe(
      "requires_approval"
    );

    expect(policyEngine.evaluate("file_read", "low", "local")).toBe("approved");
    expect(policyEngine.evaluate("file_read", "low", "cloud")).toBe("approved");
  });
});
