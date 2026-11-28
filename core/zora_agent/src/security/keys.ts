import {
  createCipheriv,
  createDecipheriv,
  createPrivateKey,
  createPublicKey,
  diffieHellman,
  generateKeyPairSync,
  hkdfSync,
  randomBytes,
  sign,
  verify
} from "crypto";

/** HKDF salt/info must match Flutter `command_envelope.dart`. */
export const ENVELOPE_HKDF_SALT = Buffer.from("zora-hkdf-salt");
export const ENVELOPE_HKDF_INFO = Buffer.from("zora-envelope-v2");

const ED25519_PKCS8_PREFIX = Buffer.from(
  "302e020100300506032b657004220420",
  "hex"
);
const ED25519_SPKI_PREFIX = Buffer.from("302a300506032b6570032100", "hex");
const X25519_PKCS8_PREFIX = Buffer.from(
  "302e020100300506032b656e04220420",
  "hex"
);
const X25519_SPKI_PREFIX = Buffer.from("302a300506032b656e032100", "hex");

export interface Ed25519KeyPair {
  publicKey: string;
  privateKey: string;
}

export function generateEd25519KeyPair(): Ed25519KeyPair {
  const { publicKey, privateKey } = generateKeyPairSync("ed25519");
  const pubDer = publicKey.export({ type: "spki", format: "der" }) as Buffer;
  const privDer = privateKey.export({ type: "pkcs8", format: "der" }) as Buffer;
  return {
    publicKey: pubDer.subarray(pubDer.length - 32).toString("hex"),
    privateKey: privDer.subarray(privDer.length - 32).toString("hex")
  };
}

function privateKeyObject(seedHex: string) {
  const seed = Buffer.from(seedHex, "hex");
  if (seed.length !== 32) {
    throw new Error("ed25519 seed must be 32 bytes");
  }
  return createPrivateKey({
    key: Buffer.concat([ED25519_PKCS8_PREFIX, seed]),
    format: "der",
    type: "pkcs8"
  });
}

function publicKeyObject(pubHex: string) {
  const pub = Buffer.from(pubHex, "hex");
  if (pub.length !== 32) {
    throw new Error("ed25519 public key must be 32 bytes");
  }
  return createPublicKey({
    key: Buffer.concat([ED25519_SPKI_PREFIX, pub]),
    format: "der",
    type: "spki"
  });
}

export function signEd25519(message: Buffer, privateKeyHex: string): string {
  return sign(null, message, privateKeyObject(privateKeyHex)).toString("hex");
}

export function verifyEd25519(
  message: Buffer,
  signatureHex: string,
  publicKeyHex: string
): boolean {
  try {
    return verify(
      null,
      message,
      publicKeyObject(publicKeyHex),
      Buffer.from(signatureHex, "hex")
    );
  } catch {
    return false;
  }
}

export interface X25519KeyPair {
  publicKey: string;
  privateKey: string;
}

export function generateX25519KeyPair(): X25519KeyPair {
  const { publicKey, privateKey } = generateKeyPairSync("x25519");
  const pubDer = publicKey.export({ type: "spki", format: "der" }) as Buffer;
  const privDer = privateKey.export({ type: "pkcs8", format: "der" }) as Buffer;
  return {
    publicKey: pubDer.subarray(pubDer.length - 32).toString("hex"),
    privateKey: privDer.subarray(privDer.length - 32).toString("hex")
  };
}

export function x25519KeyPairFromSeed(seedHex: string): X25519KeyPair {
  const seed = Buffer.from(seedHex, "hex");
  if (seed.length !== 32) {
    throw new Error("x25519 seed must be 32 bytes");
  }
  const privateKey = createPrivateKey({
    key: Buffer.concat([X25519_PKCS8_PREFIX, seed]),
    format: "der",
    type: "pkcs8"
  });
  const pubDer = createPublicKey(privateKey).export({
    type: "spki",
    format: "der"
  }) as Buffer;
  return {
    publicKey: pubDer.subarray(pubDer.length - 32).toString("hex"),
    privateKey: seed.toString("hex")
  };
}

export function x25519SharedSecret(
  privateKeyHex: string,
  peerPublicKeyHex: string
): Buffer {
  const priv = Buffer.from(privateKeyHex, "hex");
  const pub = Buffer.from(peerPublicKeyHex, "hex");
  if (priv.length !== 32 || pub.length !== 32) {
    throw new Error("x25519 keys must be 32 bytes");
  }
  const privateKey = createPrivateKey({
    key: Buffer.concat([X25519_PKCS8_PREFIX, priv]),
    format: "der",
    type: "pkcs8"
  });
  const publicKey = createPublicKey({
    key: Buffer.concat([X25519_SPKI_PREFIX, pub]),
    format: "der",
    type: "spki"
  });
  return diffieHellman({ privateKey, publicKey });
}

function hkdfEnvelopeKey(ikm: Buffer): Buffer {
  return Buffer.from(
    hkdfSync("sha256", ikm, ENVELOPE_HKDF_SALT, ENVELOPE_HKDF_INFO, 32)
  );
}

/** Token-derived HKDF. Used by HMAC tests and must not encrypt v2 bodies. */
export function deriveEnvelopeKey(token: string): Buffer {
  return hkdfEnvelopeKey(Buffer.from(token, "utf8"));
}

/** AES key from an X25519 shared secret. IKM is the raw 32-byte secret. */
export function deriveEnvelopeKeyFromShared(shared: Buffer): Buffer {
  if (shared.length < 32) {
    throw new Error("shared_secret_too_short");
  }
  return hkdfEnvelopeKey(shared.subarray(0, 32));
}

export function encryptAesGcm(
  plaintext: Buffer,
  key: Buffer,
  nonceBytes?: Buffer
): { nonce: string; ciphertext: string } {
  const nonce = nonceBytes && nonceBytes.length === 12 ? nonceBytes : randomBytes(12);
  const cipher = createCipheriv("aes-256-gcm", key, nonce);
  const encrypted = Buffer.concat([cipher.update(plaintext), cipher.final()]);
  const tag = cipher.getAuthTag();
  return {
    nonce: nonce.toString("hex"),
    ciphertext: Buffer.concat([encrypted, tag]).toString("hex")
  };
}

export function decryptAesGcm(
  ciphertextHex: string,
  nonceHex: string,
  key: Buffer
): Buffer {
  const packed = Buffer.from(ciphertextHex, "hex");
  if (packed.length < 17) {
    throw new Error("ciphertext_too_short");
  }
  const nonce = Buffer.from(nonceHex, "hex");
  if (nonce.length !== 12) {
    throw new Error("bad_nonce");
  }
  const tag = packed.subarray(packed.length - 16);
  const encrypted = packed.subarray(0, packed.length - 16);
  const decipher = createDecipheriv("aes-256-gcm", key, nonce);
  decipher.setAuthTag(tag);
  return Buffer.concat([decipher.update(encrypted), decipher.final()]);
}
