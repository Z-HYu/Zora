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
