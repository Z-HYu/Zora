import { assertLockAvailable, readAgentLock, type AgentLock } from "./lock";

/** Return false only for a refused connection. An unexpected responder must block startup. */
export async function checkAgent(lock: AgentLock, host: string, port: number): Promise<boolean> {
  if (lock.port !== port || lock.hostname !== host) {
    throw new Error(`Agent pid=${lock.pid} already uses ${lock.url}. Requested ${host}:${port}.`);
  }
  const target = host === "0.0.0.0" ? "127.0.0.1" : host === "::" ? "::1" : host;
  const url = `http://${target.includes(":") ? `[${target}]` : target}:${port}/health`;
  let response: Response;
  try {
    response = await fetch(url, { redirect: "error", signal: AbortSignal.timeout(2000) });
  } catch (error) {
    const code = (error as NodeJS.ErrnoException).code;
    if (code === "ConnectionRefused" || code === "ECONNREFUSED") return false;
    throw error;
  }
  const health = await response.json() as { ok?: boolean; name?: string; pid?: number };
  if (!response.ok || health?.ok !== true || health.name !== "@zora/agent" || health.pid !== lock.pid) {
    throw new Error(`Expected Zora Agent pid=${lock.pid} at ${url}`);
  }
  return true;
}

/** Allow a watch reload to reconnect. Only a successful bind may replace a live owner's lock. */
export async function findRunningAgent(host: string, port: number): Promise<AgentLock | null> {
  const deadline = performance.now() + 1000;
  for (;;) {
    const lock = assertLockAvailable(undefined, { ignoreSelf: true });
    if (!lock) return null;
    const healthy = await checkAgent(lock, host, port);
    const current = readAgentLock();
    if (current?.pid === lock.pid && current.startedAt === lock.startedAt &&
        current.hostname === host && current.port === port) {
      if (healthy) return lock;
      if (performance.now() >= deadline) return null;
    } else if (performance.now() >= deadline) {
      throw new Error("Agent lock changed during startup. Retry to verify the new owner.");
    }
    await Bun.sleep(100);
  }
}
