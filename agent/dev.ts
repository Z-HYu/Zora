import { checkAgent, findRunningAgent } from "./src/host/agent-health";
import { readAgentLock } from "./src/host/lock";
import { getListenHostname, getListenPort } from "./src/host/listen";

const [appDir, ...command] = process.argv.slice(2);
if (!appDir || !command.length) throw new Error("Expected an app directory and Flutter command");
const host = getListenHostname();
const port = getListenPort();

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
  const lock = await findRunningAgent(host, port);
  if (lock) {
    console.log(`Reusing Zora Agent pid=${lock.pid} at ${lock.url}`);
  } else if (!stopping) {
    agent = Bun.spawn([process.execPath, "--watch", "src/index.ts"], {
      cwd: import.meta.dir,
      stdout: "inherit",
      stderr: "inherit"
    });
    // The server writes its lock after binding. Avoid racing Flutter's desktop sidecar.
    const deadline = Date.now() + 12000;
    while (!stopping) {
      if (agent.exitCode !== null || agent.signalCode !== null || Date.now() >= deadline) {
        throw new Error(`Zora Agent failed to start at ${host}:${port}`);
      }
      const current = readAgentLock();
      if (current?.pid === agent.pid && await checkAgent(current, host, port)) break;
      await Bun.sleep(100);
    }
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
