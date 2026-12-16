import { afterEach, beforeEach, describe, expect, test } from "bun:test";
import fs from "fs";
import os from "os";
import path from "path";
import {
  DEFAULT_USER_ID,
  advertisedAgentUrl,
  advertisedHostname,
  getAppPaths,
  getListenHostname,
  getListenPort,
  getWorkspaceRoot,
  getZoraHome,
  getZoraUserId,
  migrateLegacyZoraData,
  planShellCommand,
  resolveWorkspacePath,
  setWorkspaceRoot
} from "../src/host";

describe("workspace sandbox", () => {
  let tmp: string;

  afterEach(() => {
    setWorkspaceRoot(null);
    if (tmp && fs.existsSync(tmp)) {
      fs.rmSync(tmp, { recursive: true, force: true });
    }
  });

  function makeTmp(): string {
    tmp = fs.mkdtempSync(path.join(os.tmpdir(), "zora-ws-"));
    setWorkspaceRoot(tmp);
    return tmp;
  }

  test("resolves relative files inside the workspace", () => {
    const root = makeTmp();
    expect(resolveWorkspacePath("notes.txt")).toBe(path.join(root, "notes.txt"));
    expect(resolveWorkspacePath("a/b/c.txt")).toBe(path.join(root, "a", "b", "c.txt"));
  });

  test("rejects parent traversal", () => {
    makeTmp();
    expect(() => resolveWorkspacePath("../outside.txt")).toThrow("Security Violation");
    expect(() => resolveWorkspacePath("foo/../../etc/passwd")).toThrow(
      "Security Violation"
    );
  });

  test("rejects absolute paths outside the workspace", () => {
    makeTmp();
    expect(() => resolveWorkspacePath("/etc/passwd")).toThrow("Security Violation");
  });

  test("allows a file whose name starts with dots", () => {
    const root = makeTmp();
    expect(resolveWorkspacePath("..hidden")).toBe(path.join(root, "..hidden"));
  });

  test("ZORA_WORKSPACE env wins when no override is set", () => {
    const envDir = fs.mkdtempSync(path.join(os.tmpdir(), "zora-env-"));
    tmp = envDir;
    const prev = process.env["ZORA_WORKSPACE"];
    process.env["ZORA_WORKSPACE"] = envDir;
    try {
      expect(getWorkspaceRoot()).toBe(path.resolve(envDir));
    } finally {
      if (prev === undefined) delete process.env["ZORA_WORKSPACE"];
      else process.env["ZORA_WORKSPACE"] = prev;
    }
  });
});

describe("shell adapter", () => {
  let tmp: string;

  afterEach(() => {
    setWorkspaceRoot(null);
    if (tmp && fs.existsSync(tmp)) {
      fs.rmSync(tmp, { recursive: true, force: true });
    }
  });

  test("plans powershell on win32", () => {
    tmp = fs.mkdtempSync(path.join(os.tmpdir(), "zora-sh-"));
    setWorkspaceRoot(tmp);
    const plan = planShellCommand("echo hi", "win32");
    expect(plan.argv[0]).toBe("powershell.exe");
    expect(plan.argv).toContain("-Command");
    expect(plan.argv.at(-1)).toBe("echo hi");
    expect(plan.cwd).toBe(path.resolve(tmp));
  });

  test("plans zsh/SHELL on darwin", () => {
    tmp = fs.mkdtempSync(path.join(os.tmpdir(), "zora-sh-"));
    setWorkspaceRoot(tmp);
    const prev = process.env["SHELL"];
    process.env["SHELL"] = "/bin/zsh";
    try {
      const plan = planShellCommand("echo hi", "darwin");
      expect(plan.argv).toEqual(["/bin/zsh", "-c", "echo hi"]);
    } finally {
      if (prev === undefined) delete process.env["SHELL"];
      else process.env["SHELL"] = prev;
    }
  });

  test("plans bash on linux", () => {
    tmp = fs.mkdtempSync(path.join(os.tmpdir(), "zora-sh-"));
    setWorkspaceRoot(tmp);
    const plan = planShellCommand("echo hi", "linux");
    expect(plan.argv).toEqual(["/bin/bash", "-c", "echo hi"]);
  });
});

describe("listen bind", () => {
  const keys = ["ZORA_BIND_HOST", "ZORA_BIND_LAN", "ZORA_AGENT_PORT", "PORT"] as const;
  const saved: Record<string, string | undefined> = {};

  afterEach(() => {
    for (const key of keys) {
      const value = saved[key];
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
  });

  function snapshotEnv() {
    for (const key of keys) {
      saved[key] = process.env[key];
      delete process.env[key];
    }
  }

  test("defaults to loopback and port 8080", () => {
    snapshotEnv();
    expect(getListenHostname()).toBe("127.0.0.1");
    expect(getListenPort()).toBe(8080);
  });

  test("ZORA_BIND_LAN opens all interfaces", () => {
    snapshotEnv();
    process.env["ZORA_BIND_LAN"] = "1";
    expect(getListenHostname()).toBe("0.0.0.0");
  });

  test("ZORA_BIND_HOST wins over LAN flag", () => {
    snapshotEnv();
    process.env["ZORA_BIND_LAN"] = "1";
    process.env["ZORA_BIND_HOST"] = "127.0.0.1";
    expect(getListenHostname()).toBe("127.0.0.1");
  });

  test("ZORA_AGENT_PORT is preferred over PORT", () => {
    snapshotEnv();
    process.env["PORT"] = "9000";
    process.env["ZORA_AGENT_PORT"] = "8088";
    expect(getListenPort()).toBe(8088);
  });

  test("advertised URL uses loopback when bound locally", () => {
    snapshotEnv();
    expect(advertisedHostname()).toBe("127.0.0.1");
    expect(advertisedAgentUrl()).toBe("ws://127.0.0.1:8080");
  });
});

describe("unified single-root paths", () => {
  const createdDirs: string[] = [];
  let savedZoraHome: string | undefined;
  let savedZoraUser: string | undefined;

  beforeEach(() => {
    savedZoraHome = process.env["ZORA_HOME"];
    savedZoraUser = process.env["ZORA_USER"];
  });

  afterEach(() => {
    if (savedZoraHome === undefined) delete process.env["ZORA_HOME"];
    else process.env["ZORA_HOME"] = savedZoraHome;
    savedZoraHome = undefined;

    if (savedZoraUser === undefined) delete process.env["ZORA_USER"];
    else process.env["ZORA_USER"] = savedZoraUser;
    savedZoraUser = undefined;

    while (createdDirs.length > 0) {
      const dir = createdDirs.pop()!;
      if (fs.existsSync(dir)) {
        fs.rmSync(dir, { recursive: true, force: true });
      }
    }
  });

  function makeTmp(prefix: string): string {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), prefix));
    createdDirs.push(dir);
    return dir;
  }

  test("splits app-level under ~/.zora and user-level under ~/.zora/users/<userId>", () => {
    const customHome = makeTmp("zora-home-");
    process.env["ZORA_HOME"] = customHome;
    delete process.env["ZORA_USER"];

    expect(getZoraHome("Zora")).toBe(path.resolve(customHome));
    const paths = getAppPaths("Zora");
    expect(paths.home).toBe(path.resolve(customHome));
    expect(paths.state).toBe(path.join(paths.home, "state"));
    expect(paths.log).toBe(path.join(paths.home, "logs"));
    expect(paths.usersRoot).toBe(path.join(paths.home, "users"));
    expect(paths.userId).toBe(DEFAULT_USER_ID);
    expect(paths.userHome).toBe(path.join(paths.usersRoot, "default"));
    expect(paths.data).toBe(path.join(paths.userHome, "data"));
    expect(paths.skills).toBe(path.join(paths.userHome, "skills"));
    expect(paths.artifacts).toBe(path.join(paths.userHome, "artifacts"));
    expect(paths.captures).toBe(path.join(paths.userHome, "captures"));
    expect(paths.workspace).toBe(path.join(paths.userHome, "workspace"));

    // Respects ZORA_USER and sanitizes unsafe characters / dot segments
    process.env["ZORA_USER"] = "alice";
    const alicePaths = getAppPaths("Zora");
    expect(alicePaths.userId).toBe("alice");
    expect(alicePaths.data).toBe(path.join(paths.usersRoot, "alice", "data"));
    expect(alicePaths.state).toBe(paths.state);
    expect(alicePaths.log).toBe(paths.log);

    expect(getZoraUserId("..")).toBe("default");
    expect(getZoraUserId(".")).toBe("default");
    const sanitizedPaths = getAppPaths("Zora", customHome, "../evil");
    expect(path.dirname(sanitizedPaths.userHome)).toBe(paths.usersRoot);
    expect(sanitizedPaths.userId).not.toContain("/");
    expect(sanitizedPaths.userId).not.toContain("\\");
  });

  test("migrateLegacyZoraData copies app-level state/logs and relocates user data into users/default", () => {
    const legacyRoot = makeTmp("zora-legacy-");
    const legacyPaths = {
      data: path.join(legacyRoot, "data"),
      log: path.join(legacyRoot, "log"),
      cache: path.join(legacyRoot, "cache")
    };
    const targetHome = makeTmp("zora-target-");
    const targetPaths = getAppPaths("Zora", targetHome);

    fs.mkdirSync(path.join(legacyPaths.data, "skills", "demo"), { recursive: true });
    fs.mkdirSync(path.join(legacyPaths.cache, "captures"), { recursive: true });
    fs.mkdirSync(legacyPaths.log, { recursive: true });

    fs.writeFileSync(path.join(legacyPaths.data, "zora.db"), "legacy-db");
    fs.writeFileSync(path.join(legacyPaths.data, "device-identity.json"), "{\"deviceId\":\"old\"}");
    fs.writeFileSync(path.join(legacyPaths.data, "agent.lock"), "{\"pid\":999}");
    fs.writeFileSync(path.join(legacyPaths.data, "skills", "demo", "SKILL.md"), "# demo");
    fs.writeFileSync(path.join(legacyPaths.cache, "captures", "cap1.png"), "png");
    fs.writeFileSync(path.join(legacyPaths.log, "agent-2026-12-16.log"), "line1\n");

    // Pre-existing target file must never be overwritten
    fs.mkdirSync(targetPaths.state, { recursive: true });
    fs.writeFileSync(path.join(targetPaths.state, "security-policy.json"), "{\"denylist\":[\"keep\"]}");
    fs.writeFileSync(path.join(legacyPaths.data, "security-policy.json"), "{\"denylist\":[\"old\"]}");

    const first = migrateLegacyZoraData(targetPaths, legacyPaths);
    expect(first.migrated.length).toBeGreaterThanOrEqual(5);

    expect(fs.readFileSync(path.join(targetPaths.data, "zora.db"), "utf8")).toBe("legacy-db");
    expect(fs.readFileSync(path.join(targetPaths.state, "device-identity.json"), "utf8")).toBe(
      "{\"deviceId\":\"old\"}"
    );
    expect(fs.existsSync(path.join(targetPaths.state, "agent.lock"))).toBe(false);
    expect(fs.readFileSync(path.join(targetPaths.state, "security-policy.json"), "utf8")).toBe(
      "{\"denylist\":[\"keep\"]}"
    );
    expect(fs.readFileSync(path.join(targetPaths.skills, "demo", "SKILL.md"), "utf8")).toBe(
      "# demo"
    );
    expect(fs.readFileSync(path.join(targetPaths.captures, "cap1.png"), "utf8")).toBe("png");
    expect(fs.readFileSync(path.join(targetPaths.log, "agent-2026-12-16.log"), "utf8")).toBe(
      "line1\n"
    );

    // Second run is a no-op
    const second = migrateLegacyZoraData(targetPaths, legacyPaths);
    expect(second.migrated).toEqual([]);
  });

  test("migrateLegacyZoraData relocates flat ~/.zora user dirs and skips user data for non-default users", () => {
    const flatHome = makeTmp("zora-flat-");
    fs.mkdirSync(path.join(flatHome, "data"), { recursive: true });
    fs.mkdirSync(path.join(flatHome, "skills", "custom"), { recursive: true });
    fs.mkdirSync(path.join(flatHome, "artifacts", "run_1"), { recursive: true });
    fs.mkdirSync(path.join(flatHome, "captures"), { recursive: true });

    fs.writeFileSync(path.join(flatHome, "data", "zora.db"), "flat-db");
    fs.writeFileSync(path.join(flatHome, "skills", "custom", "SKILL.md"), "# custom");
    fs.writeFileSync(path.join(flatHome, "artifacts", "run_1", "tc_1.txt"), "out");

    const emptyLegacy = {
      data: path.join(makeTmp("zora-nolegacy-"), "data"),
      log: path.join(makeTmp("zora-nolegacy-log-"), "log"),
      cache: path.join(makeTmp("zora-nolegacy-cache-"), "cache")
    };

    // Non-default user must NOT inherit default user's flat dirs
    const bobPaths = getAppPaths("Zora", flatHome, "bob");
    const bobRes = migrateLegacyZoraData(bobPaths, emptyLegacy);
    expect(bobRes.migrated).toEqual([]);
    expect(fs.existsSync(path.join(bobPaths.data, "zora.db"))).toBe(false);
    expect(fs.existsSync(path.join(flatHome, "data", "zora.db"))).toBe(true);

    // Default user relocates flat dirs and cleans up empty top-level user folders
    const defaultPaths = getAppPaths("Zora", flatHome, "default");
    const defRes = migrateLegacyZoraData(defaultPaths, emptyLegacy);
    expect(defRes.migrated.length).toBeGreaterThanOrEqual(3);
    expect(fs.readFileSync(path.join(defaultPaths.data, "zora.db"), "utf8")).toBe("flat-db");
    expect(fs.readFileSync(path.join(defaultPaths.skills, "custom", "SKILL.md"), "utf8")).toBe(
      "# custom"
    );
    expect(fs.readFileSync(path.join(defaultPaths.artifacts, "run_1", "tc_1.txt"), "utf8")).toBe(
      "out"
    );
    expect(fs.existsSync(path.join(flatHome, "data"))).toBe(false);
    expect(fs.existsSync(path.join(flatHome, "skills"))).toBe(false);
    expect(fs.existsSync(path.join(flatHome, "artifacts"))).toBe(false);
    expect(fs.existsSync(path.join(flatHome, "captures"))).toBe(false);
  });
});
