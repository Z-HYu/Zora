import { expect, test, describe } from "bun:test";
import { toolRegistry } from "../src/tools/registry";
import { policyEngine } from "../src/policies/engine";
import fs from "fs";
import path from "path";

describe("Tool Registry & Execution Tests", () => {
  test("toolRegistry lists all registered tools", () => {
    const tools = toolRegistry.listTools();
    expect(tools.length).toBeGreaterThanOrEqual(3);
    expect(tools.map(t => t.name)).toContain("file.read");
    expect(tools.map(t => t.name)).toContain("file.write");
    expect(tools.map(t => t.name)).toContain("shell.run");
  });

  test("file.read and file.write within workspace constraints", async () => {
    const testFile = "test_artifact_temp.txt";
    const writeTool = toolRegistry.getTool("file.write");
    const readTool = toolRegistry.getTool("file.read");

    expect(writeTool).toBeDefined();
    expect(readTool).toBeDefined();

    // Write file
    const writeRes = await writeTool!.execute({ path: testFile, content: "Zora Safety Verification" });
    expect(writeRes).toEqual({ success: true, path: testFile });

    // Read file
    const readRes = await readTool!.execute({ path: testFile });
    expect(readRes.content).toBe("Zora Safety Verification");

    // Clean up
    const absolutePath = path.resolve("/Users/a1111/workspace/Zora", testFile);
    if (fs.existsSync(absolutePath)) {
      fs.unlinkSync(absolutePath);
    }
  });

  test("file.read security boundary traversal violation", async () => {
    const readTool = toolRegistry.getTool("file.read");
    expect(readTool).toBeDefined();

    // Traversal outside workspace
    expect(
      readTool!.execute({ path: "../outside_file.txt" })
    ).rejects.toThrow("Security Violation");

    expect(
      readTool!.execute({ path: "/etc/passwd" })
    ).rejects.toThrow("Security Violation");
  });

  test("shell.run subprocess spawning", async () => {
    const shellTool = toolRegistry.getTool("shell.run");
    expect(shellTool).toBeDefined();

    const res = await shellTool!.execute({ command: "echo 'Zora Shell Spawner'" });
    expect(res.exitCode).toBe(0);
    expect(res.stdout).toContain("Zora Shell Spawner");
  });

  test("policyEngine risk classification evaluations", () => {
    // High risk always requires approval
    expect(policyEngine.evaluate("shell.run", "high", "local")).toBe("requires_approval");
    expect(policyEngine.evaluate("shell.run", "high", "cloud")).toBe("requires_approval");

    // Medium risk auto-approves only under local modes
    expect(policyEngine.evaluate("file.write", "medium", "local_only")).toBe("approved");
    expect(policyEngine.evaluate("file.write", "medium", "local")).toBe("approved");
    expect(policyEngine.evaluate("file.write", "medium", "cloud")).toBe("requires_approval");

    // Low risk always auto-approves
    expect(policyEngine.evaluate("file.read", "low", "local")).toBe("approved");
    expect(policyEngine.evaluate("file.read", "low", "cloud")).toBe("approved");
  });
});
