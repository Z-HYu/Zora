import os from "os";

export const DEFAULT_AGENT_PORT = 8080;

/**
 * Desktop Node binds loopback by default so the Agent is not on the LAN.
 * Opt into all-interfaces with `ZORA_BIND_LAN=1` (or `true`).
 * `ZORA_BIND_HOST` wins when set.
 */
export function getListenHostname(): string {
  const explicit = process.env["ZORA_BIND_HOST"]?.trim();
  if (explicit) return explicit;

  const lan =
    process.env["ZORA_BIND_LAN"] === "1" ||
    process.env["ZORA_BIND_LAN"] === "true";
  return lan ? "0.0.0.0" : "127.0.0.1";
}

/** Hostname a Control client should dial (LAN IP when bound to 0.0.0.0). */
export function advertisedHostname(): string {
  const bound = getListenHostname();
  if (bound === "0.0.0.0" || bound === "::") {
    return firstPrivateIPv4() ?? "127.0.0.1";
  }
  return bound;
}

export function advertisedAgentUrl(): string {
  return `ws://${advertisedHostname()}:${getListenPort()}`;
}

function firstPrivateIPv4(): string | null {
  const ifaces = os.networkInterfaces();
  for (const addrs of Object.values(ifaces)) {
    if (!addrs) continue;
    for (const addr of addrs) {
      if (addr.family !== "IPv4" || addr.internal) continue;
      const ip = addr.address;
      if (
        ip.startsWith("10.") ||
        ip.startsWith("192.168.") ||
        /^172\.(1[6-9]|2\d|3[0-1])\./.test(ip)
      ) {
        return ip;
      }
    }
  }
  return null;
}

export function getListenPort(): number {
  const raw =
    process.env["ZORA_AGENT_PORT"] ??
    process.env["PORT"] ??
    String(DEFAULT_AGENT_PORT);
  const n = Number(raw);
  return Number.isFinite(n) && n > 0 ? n : DEFAULT_AGENT_PORT;
}
