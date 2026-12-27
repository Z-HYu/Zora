import { withLocale } from "../src/i18n/locale";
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
    expect(() => withLocale("zh", () => resolveWorkspacePath("../outside.txt"))).toThrow("超出工作区范围");
    expect(() => withLocale("en", () => resolveWorkspacePath("foo/../../etc/passwd"))).toThrow(
      "Security Violation"
    );
  });

  test("rejects absolute paths outside the workspace", () => {
    makeTmp();
    expect(() => withLocale("en", () => resolveWorkspacePath("/etc/passwd"))).toThrow("Security Violation");
  });

  test("allows a file whose name starts with dots", () => {
    const root = makeTmp();
    expect(resolveWorkspacePath("..hidden")).toBe(path.join(root, "..hidden"));
  });

  test("the source checkout is the default workspace when no override is set", () => {
    const prev = process.env["ZORA_WORKSPACE"];
    delete process.env["ZORA_WORKSPACE"];
    try {
      const root = path.resolve(import.meta.dir, "../..");
      expect(getWorkspaceRoot()).toBe(root);
      expect(fs.existsSync(path.join(root, "client/pubspec.yaml"))).toBe(true);
    } finally {
      if (prev !== undefined) process.env["ZORA_WORKSPACE"] = prev;
    }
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
});
