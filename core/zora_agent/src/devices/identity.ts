import { createHmac, randomBytes } from "crypto";
import fs from "fs";
import os from "os";
import path from "path";
import { zoraPaths } from "../host";
import { generateEd25519KeyPair, generateX25519KeyPair } from "../security/keys";

export interface NodeIdentity {
  deviceId: string;
  name: string;
  createdAt: number;
  pairingSecret: string;
  publicKey: string;
  privateKey: string;
  ecdhPublicKey: string;
  ecdhPrivateKey: string;
}

let overrideDir: string | null = null;
let cached: NodeIdentity | null = null;

export function setIdentityDir(dir: string | null): void {
  overrideDir = dir;
  cached = null;
}

export function getIdentityDir(): string {
  return overrideDir ?? zoraPaths.state;
}

function identityPath(): string {
  return path.join(getIdentityDir(), "device-identity.json");
}

function persistIdentity(identity: NodeIdentity): void {
  const file = identityPath();
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, JSON.stringify(identity, null, 2), "utf8");
}

function withCryptoKeys(parsed: NodeIdentity): NodeIdentity {
  let next = parsed;
  let changed = false;
  if (!parsed.publicKey || !parsed.privateKey) {
    next = { ...next, ...generateEd25519KeyPair() };
    changed = true;
  }
  if (!parsed.ecdhPublicKey || !parsed.ecdhPrivateKey) {
    const ecdh = generateX25519KeyPair();
    next = {
      ...next,
      ecdhPublicKey: ecdh.publicKey,
      ecdhPrivateKey: ecdh.privateKey
    };
    changed = true;
  }
  if (changed) persistIdentity(next);
  return next;
}

export function loadOrCreateIdentity(): NodeIdentity {
  if (cached) return cached;
  const file = identityPath();
  try {
    if (fs.existsSync(file)) {
      const parsed = JSON.parse(fs.readFileSync(file, "utf8")) as NodeIdentity;
      if (parsed.deviceId && parsed.pairingSecret) {
        cached = withCryptoKeys(parsed);
        return cached;
      }
    }
  } catch {
    // rewrite below
  }
  const keys = generateEd25519KeyPair();
  const ecdh = generateX25519KeyPair();
  const identity: NodeIdentity = {
    deviceId: `node_${randomBytes(6).toString("hex")}`,
    name: os.hostname() || "Zora Node",
    createdAt: Date.now(),
    pairingSecret: randomBytes(32).toString("hex"),
    publicKey: keys.publicKey,
    privateKey: keys.privateKey,
    ecdhPublicKey: ecdh.publicKey,
    ecdhPrivateKey: ecdh.privateKey
  };
  persistIdentity(identity);
  cached = identity;
  return identity;
}

export function deriveClientToken(clientId: string, pairedAt: number): string {
  const secret = loadOrCreateIdentity().pairingSecret;
  return createHmac("sha256", secret)
    .update(`${clientId}:${pairedAt}`)
    .digest("hex");
}
