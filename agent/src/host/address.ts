import os from "os";

let overrideLocal: string[] | null = null;

/** Tests pin the "this machine" address set. */
export function setHostLocalAddressesForTest(addrs: string[] | null): void {
  overrideLocal = addrs;
}

export function normalizeRemoteAddress(address: string): string {
  let ip = address.trim().toLowerCase();
  if (ip.startsWith("::ffff:")) ip = ip.slice("::ffff:".length);
  const zone = ip.indexOf("%");
  if (zone >= 0) ip = ip.slice(0, zone);
  return ip;
}

export function isLoopbackAddress(address: string): boolean {
  const ip = normalizeRemoteAddress(address);
  return (
    ip === "127.0.0.1" ||
    ip === "::1" ||
    ip === "localhost" ||
    ip.startsWith("127.")
  );
}

export function hostLocalAddresses(): string[] {
  if (overrideLocal) return [...overrideLocal];
  const out: string[] = ["127.0.0.1", "::1"];
  const ifaces = os.networkInterfaces();
  for (const addrs of Object.values(ifaces)) {
    if (!addrs) continue;
    for (const addr of addrs) {
      const ip = normalizeRemoteAddress(String(addr.address ?? ""));
      if (ip) out.push(ip);
    }
  }
  return out;
}

/** Loopback or an address assigned to this host (same-machine LAN bind). */
export function isHostLocalAddress(address: string): boolean {
  const ip = normalizeRemoteAddress(address);
  if (!ip) return false;
  if (isLoopbackAddress(ip)) return true;
  return hostLocalAddresses().includes(ip);
}

export function remoteAddressOf(ws: unknown): string {
  if (!ws || typeof ws !== "object") return "";
  const raw = (ws as { remoteAddress?: unknown }).remoteAddress;
  return typeof raw === "string" ? raw : "";
}
