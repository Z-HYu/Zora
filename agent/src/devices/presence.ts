import type { PairedClient } from "./pairing";
import { findClientById, listPairedClients } from "./pairing";
import { loadOrCreateIdentity } from "./identity";
import { advertisedAgentUrl, isHostLocalAddress, remoteAddressOf } from "../host";

export interface SocketIdentity {
  kind: "local_ui" | "paired" | "untrusted";
  clientId?: string;
  name?: string;
}

const sockets = new Map<unknown, SocketIdentity>();

export function noteSocketOpen(ws: unknown): void {
  const kind = isHostLocalAddress(remoteAddressOf(ws))
    ? "local_ui"
    : "untrusted";
  sockets.set(ws, { kind });
}

export function resetPresence(): void {
  sockets.clear();
}

export function noteSocketClose(ws: unknown): void {
  sockets.delete(ws);
}

export function identifySocket(ws: unknown, identity: SocketIdentity): void {
  sockets.set(ws, identity);
}

export function socketIdentity(ws: unknown): SocketIdentity | undefined {
  return sockets.get(ws);
}

/** Local UI, or a paired Control whose pairing record still exists. */
export function isAuthorizedSubscriber(ws: unknown): boolean {
  const id = sockets.get(ws);
  if (!id) return false;
  if (id.kind === "local_ui") return true;
  if (id.kind === "paired" && id.clientId && findClientById(id.clientId)) {
    return true;
  }
  return false;
}

export function forEachAuthorizedSocket(fn: (ws: unknown) => void): void {
  for (const ws of sockets.keys()) {
    if (isAuthorizedSubscriber(ws)) fn(ws);
  }
}

/** Drop paired identity for every live socket of this client. */
export function forgetClientSockets(clientId: string): unknown[] {
  const affected: unknown[] = [];
  for (const [ws, id] of sockets) {
    if (id.clientId === clientId) {
      sockets.set(ws, { kind: "untrusted" });
      affected.push(ws);
    }
  }
  return affected;
}

export function closeSockets(list: unknown[]): void {
  for (const ws of list) {
    const sock = ws as { close?: (code?: number, reason?: string) => void };
    try {
      sock.close?.(4001, "pairing_revoked");
    } catch {
      // ignore dead sockets
    }
  }
}

export function isClientOnline(clientId: string): boolean {
  for (const id of sockets.values()) {
    if (id.kind === "paired" && id.clientId === clientId) return true;
  }
  return false;
}

export function listDevices() {
  const node = loadOrCreateIdentity();
  const clients: Array<PairedClient & { online: boolean }> = listPairedClients().map(
    (c) => ({
      ...c,
      online: isClientOnline(c.clientId)
    })
  );
  return {
    node: {
      deviceId: node.deviceId,
      name: node.name,
      url: advertisedAgentUrl(),
      platform: process.platform,
      online: true,
      role: "node"
    },
    clients: clients.map((c) => ({
      clientId: c.clientId,
      name: c.name,
      pairedAt: c.pairedAt,
      online: c.online,
      role: "control"
    }))
  };
}
