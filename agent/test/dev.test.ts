import { afterEach, expect, test } from "bun:test";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { readAgentLock, writeAgentLock } from "../src/host/lock";

const host = "127.0.0.1";
let home: string;

afterEach(() => {
  if (home) fs.rmSync(home, { recursive: true, force: true });
});

function launch(port: number, script: string) {
  return Bun.spawn([process.execPath, "dev.ts", home, process.execPath, "-e", script], {
    cwd: path.resolve(import.meta.dir, ".."),
    env: {
      ...process.env,
      ZORA_HOME: home,
      ZORA_WORKSPACE: home,
      ZORA_BIND_HOST: host,
      ZORA_AGENT_PORT: String(port)
    },
    stdout: "pipe",
    stderr: "pipe"
  });
}

test("dev reuses a healthy lock owner and refuses a mismatched health PID", async () => {
  home = fs.mkdtempSync(path.join(os.tmpdir(), "zora-dev-"));
  const file = path.join(home, "state", "agent.lock");
  let pid = process.pid;
  const server = Bun.serve({
    hostname: host,
    port: 0,
    fetch: () => Response.json({ ok: true, name: "@zora/agent", pid })
  });
  try {
    const port = server.port!;
    writeAgentLock({ pid, port, hostname: host, url: `ws://${host}:${port}`, startedAt: Date.now() }, file);
    const app = launch(port, "process.exit(7)");
    expect(await app.exited).toBe(7);
    expect(await new Response(app.stdout).text()).toContain("Reusing Zora Agent");
    pid++;
    const mismatch = launch(port, "process.exit(0)");
    expect(await mismatch.exited).toBe(1);
    expect(await new Response(mismatch.stderr).text()).toContain("Expected Zora Agent");
    expect(readAgentLock(file)?.pid).toBe(process.pid);
  } finally {
    server.stop(true);
  }
});

test("dev starts the watcher before the UI and stops it on UI exit", async () => {
  home = fs.mkdtempSync(path.join(os.tmpdir(), "zora-dev-"));
  const server = Bun.serve({ hostname: host, port: 0, fetch: () => new Response() });
  const port = server.port!;
  server.stop(true);
  const app = launch(port, 'process.exit(await Bun.file("state/agent.lock").exists() ? 0 : 1)');
  expect(await app.exited).toBe(0);
  expect(readAgentLock(path.join(home, "state", "agent.lock"))).toBeNull();
}, 20000);

function liveLockWithoutListener() {
  home = fs.mkdtempSync(path.join(os.tmpdir(), "zora-dev-"));
  const file = path.join(home, "state", "agent.lock");
  const server = Bun.serve({ hostname: host, port: 0, fetch: () => new Response() });
  const port = server.port!;
  server.stop(true);
  const lock = { pid: process.pid, port, hostname: host, url: `ws://${host}:${port}`, startedAt: Date.now() };
  writeAgentLock(lock, file);
  return { file, lock, port };
}

test("dev replaces a live PID lock after persistent connection refusal and verifies the new watcher", async () => {
  const { file, port } = liveLockWithoutListener();
  const app = launch(port, `
    const lock = await Bun.file("state/agent.lock").json();
    const health = await fetch("http://127.0.0.1:${port}/health").then(r => r.json());
    process.exit(lock.pid !== ${process.pid} && health.pid === lock.pid && health.ok ? 0 : 1);
  `);
  expect(await app.exited).toBe(0);
  expect(readAgentLock(file)).toBeNull();
}, 20000);

test("dev reuses a watcher that resumes listening during a reload", async () => {
  const { file, lock, port } = liveLockWithoutListener();
  const app = launch(port, "process.exit(7)");
  await Bun.sleep(250);
  const server = Bun.serve({
    hostname: host, port,
    fetch: () => Response.json({ ok: true, name: "@zora/agent", pid: lock.pid })
  });
  try {
    expect(await app.exited).toBe(7);
    expect(readAgentLock(file)).toEqual(lock);
  } finally {
    server.stop(true);
  }
});

test("dev preserves a live lock for a different configured port", async () => {
  const { file, lock, port } = liveLockWithoutListener();
  const app = launch(port === 65535 ? 65534 : port + 1, "process.exit(7)");
  expect(await app.exited).toBe(1);
  expect(await new Response(app.stderr).text()).toContain("already uses");
  expect(readAgentLock(file)).toEqual(lock);
});
