import { isPidAlive, readAgentLock } from "./src/host/lock";
import { getListenHostname, getListenPort } from "./src/host/listen";

const [appDir, ...command] = process.argv.slice(2);
if (!appDir || !command.length) throw new Error("Expected an app directory and Flutter command");
const host = getListenHostname();
const port = getListenPort();
const target = host === "0.0.0.0" ? "127.0.0.1" : host === "::" ? "::1" : host;
const url = `http://${target.includes(":") ? `[${target}]` : target}:${port}/health`;

async function checkAgent(pid: number) {
  const response = await fetch(url, { redirect: "error", signal: AbortSignal.timeout(2000) });
  const health = await response.json() as { ok?: boolean; name?: string; pid?: number };
  if (!response.ok || health?.ok !== true || health.name !== "@zora/agent" || health.pid !== pid) {
    throw new Error(`Expected Zora Agent pid=${pid} at ${url}`);
  }
}

const lock = readAgentLock();
let agent: Bun.Subprocess | undefined;
let app: Bun.Subprocess | undefined;
let stopping = false;

function stopChildren() {
  stopping = true;
  if (app && app.exitCode === null) app.kill();
  if (agent && agent.exitCode === null) agent.kill();
}
process.once("SIGTERM", stopChildren);
process.once("SIGINT", stopChildren);

try {
  if (lock && isPidAlive(lock.pid)) {
    if (lock.port !== port || lock.hostname !== host) {
      throw new Error(`Agent pid=${lock.pid} already uses ${lock.url}. Requested ${host}:${port}.`);
    }
    await checkAgent(lock.pid);
    console.log(`Reusing Zora Agent pid=${lock.pid} at ${lock.url}`);
  } else {
    agent = Bun.spawn([process.execPath, "--watch", "src/index.ts"], {
      cwd: import.meta.dir,
      stdout: "inherit",
      stderr: "inherit"
    });
    // The server writes its lock after binding. Avoid racing Flutter's desktop sidecar.
    const deadline = Date.now() + 12000;
    while (readAgentLock()?.pid !== agent.pid) {
      if (stopping || agent.exitCode !== null || Date.now() >= deadline) {
        throw new Error(`Zora Agent failed to start at ${host}:${port}`);
      }
      await Bun.sleep(100);
    }
    await checkAgent(agent.pid);
  }

  if (!stopping) {
    app = Bun.spawn(command, {
      cwd: appDir,
      stdin: "inherit",
      stdout: "inherit",
      stderr: "inherit"
    });
    process.exitCode = await app.exited;
  }
} finally {
  if (agent && agent.exitCode === null) {
    agent.kill();
    await agent.exited;
  }
}
