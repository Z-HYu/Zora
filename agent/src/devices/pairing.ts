import { t } from "../i18n/locale";
import fs from "fs";
import path from "path";
import { randomInt } from "crypto";
import { advertisedAgentUrl } from "../host";
import {
  deriveClientToken,
  getIdentityDir,
  loadOrCreateIdentity
} from "./identity";
import { resetReplayState } from "./replay";

export interface PairingSession {
  code: string;
  expiresAt: number;
}

export interface PairedClient {
  clientId: string;
  name: string;
  token: string;
  pairedAt: number;
  /** Ed25519 public key hex. Present after P4 pairing; HMAC-only clients omit it. */
  publicKey?: string;
  /** X25519 public key hex. Required for envelope v2. */
  ecdhPublicKey?: string;
}

export interface PairingOffer {
  deviceId: string;
  name: string;
  url: string;
  code: string;
  expiresAt: number;
  qrPayload: string;
}

const PAIRING_TTL_MS = 5 * 60 * 1000;
let session: PairingSession | null = null;
let clients: PairedClient[] = [];
let clientsLoaded = false;

function pairedPath(): string {
  return path.join(getIdentityDir(), "paired-clients.json");
}

function loadClients(): PairedClient[] {
  if (clientsLoaded) return clients;
  clientsLoaded = true;
  try {
    const file = pairedPath();
    if (fs.existsSync(file)) {
      const parsed = JSON.parse(fs.readFileSync(file, "utf8"));
      if (Array.isArray(parsed)) clients = parsed as PairedClient[];
    }
  } catch {
    clients = [];
  }
  return clients;
}

function saveClients(): void {
  const file = pairedPath();
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, JSON.stringify(clients, null, 2), "utf8");
}

export function resetPairingState(): void {
  session = null;
  clients = [];
  clientsLoaded = false;
  resetReplayState();
}

export function startPairing(): PairingOffer {
  const identity = loadOrCreateIdentity();
  const code = String(randomInt(0, 1_000_000)).padStart(6, "0");
  session = { code, expiresAt: Date.now() + PAIRING_TTL_MS };
  const url = advertisedAgentUrl();
  const offer = {
    deviceId: identity.deviceId,
    name: identity.name,
    url,
    code,
    expiresAt: session.expiresAt
  };
  return {
    ...offer,
    qrPayload: JSON.stringify({ v: 1, ...offer })
  };
}

export function pairClient(
  code: string,
  clientId: string,
  name: string,
  clientPublicKey?: string,
  clientEcdhPublicKey?: string
): { client: PairedClient; deviceId: string; nodeName: string; url: string } {
  const identity = loadOrCreateIdentity();
  if (!session) {
    throw new Error(t("pairing.inactive"));
  }
  if (Date.now() > session.expiresAt) {
    session = null;
    throw new Error(t("pairing.expired"));
  }
  if (code.trim() !== session.code) {
    throw new Error(t("pairing.invalid"));
  }
  loadClients();
  const pairedAt = Date.now();
  const token = deriveClientToken(clientId, pairedAt);
  const client: PairedClient = {
    clientId,
    name,
    token,
    pairedAt,
    ...(clientPublicKey ? { publicKey: clientPublicKey } : {}),
    ...(clientEcdhPublicKey ? { ecdhPublicKey: clientEcdhPublicKey } : {})
  };
  clients = clients.filter((c) => c.clientId !== clientId);
  clients.push(client);
  saveClients();
  session = null;
  return {
    client,
    deviceId: identity.deviceId,
    nodeName: identity.name,
    url: advertisedAgentUrl()
  };
}

export function findClientByToken(token: string): PairedClient | null {
  if (!token) return null;
  return loadClients().find((c) => c.token === token) ?? null;
}

export function findClientById(clientId: string): PairedClient | null {
  return loadClients().find((c) => c.clientId === clientId) ?? null;
}

export function listPairedClients(): PairedClient[] {
  return [...loadClients()];
}

export function revokeClient(clientId: string): boolean {
  loadClients();
  const before = clients.length;
  clients = clients.filter((c) => c.clientId !== clientId);
  if (clients.length === before) return false;
  saveClients();
  return true;
}
