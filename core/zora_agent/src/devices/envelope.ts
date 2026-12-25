import { createHmac } from "crypto";
import type { ContentPart, PrivacyMode } from "../events/protocol";
import {
  decryptAesGcm,
  deriveEnvelopeKeyFromShared,
  encryptAesGcm,
  signEd25519,
  verifyEd25519,
  x25519SharedSecret
} from "../security/keys";

export interface CommandEnvelope {
  version?: 1 | 2;
  commandId: string;
  actorId: string;
  targetDeviceId: string;
  intent: string;
  content: ContentPart[];
  requestedPrivacy: PrivacyMode;
  expiresAt: number;
  modelId?: string;
  runId?: string;
  threadId?: string;
  signature: string;
  nonce?: string;
  ciphertext?: string;
}

export type UnsignedEnvelope = Omit<
  CommandEnvelope,
  "signature" | "nonce" | "ciphertext"
>;

export interface OpenEnvelopeOk {
  ok: true;
  envelope: CommandEnvelope;
}

export interface OpenEnvelopeErr {
  ok: false;
  error: string;
}

/**
 * HMAC v1 canonical form. Flutter `CommandEnvelope.canonicalize` must match.
 * Includes empty modelId/runId/threadId so those fields are signed even when omitted.
 */
export function canonicalizeEnvelope(env: UnsignedEnvelope): string {
  return [
    env.commandId,
    env.actorId,
    env.targetDeviceId,
    env.intent,
    String(env.expiresAt),
    env.requestedPrivacy,
    env.modelId ?? "",
    env.runId ?? "",
    env.threadId ?? "",
    JSON.stringify(env.content)
  ].join("\n");
}

/** Ed25519 v2 canonical form covers metadata + ciphertext, never plaintext. */
export function canonicalizeEnvelopeV2(env: {
  commandId: string;
  actorId: string;
  targetDeviceId: string;
  intent: string;
  expiresAt: number;
  requestedPrivacy: string;
  modelId?: string;
  runId?: string;
  threadId?: string;
  nonce: string;
  ciphertext: string;
}): string {
  return [
    "2",
    env.commandId,
    env.actorId,
    env.targetDeviceId,
    env.intent,
    String(env.expiresAt),
    env.requestedPrivacy,
    env.modelId ?? "",
    env.runId ?? "",
    env.threadId ?? "",
    env.nonce,
    env.ciphertext
  ].join("\n");
}

export function signEnvelope(
  unsigned: UnsignedEnvelope,
  secret: string
): CommandEnvelope {
  const signature = createHmac("sha256", secret)
    .update(canonicalizeEnvelope(unsigned))
    .digest("hex");
  return { ...unsigned, version: unsigned.version ?? 1, signature };
}

export function sealEnvelope(
  unsigned: UnsignedEnvelope,
  opts: {
    privateKey: string;
    ecdhPrivateKey: string;
    peerEcdhPublicKey: string;
    nonce?: Buffer;
  }
): CommandEnvelope {
  const shared = x25519SharedSecret(
    opts.ecdhPrivateKey,
    opts.peerEcdhPublicKey
  );
  const key = deriveEnvelopeKeyFromShared(shared);
  const { nonce, ciphertext } = encryptAesGcm(
    Buffer.from(JSON.stringify(unsigned.content), "utf8"),
    key,
    opts.nonce
  );
  const canonical = canonicalizeEnvelopeV2({
    commandId: unsigned.commandId,
    actorId: unsigned.actorId,
    targetDeviceId: unsigned.targetDeviceId,
    intent: unsigned.intent,
    expiresAt: unsigned.expiresAt,
    requestedPrivacy: unsigned.requestedPrivacy,
    modelId: unsigned.modelId,
    runId: unsigned.runId,
    threadId: unsigned.threadId,
    nonce,
    ciphertext
  });
  const signature = signEd25519(Buffer.from(canonical, "utf8"), opts.privateKey);
  return {
    version: 2,
    commandId: unsigned.commandId,
    actorId: unsigned.actorId,
    targetDeviceId: unsigned.targetDeviceId,
    intent: unsigned.intent,
    content: [],
    requestedPrivacy: unsigned.requestedPrivacy,
    expiresAt: unsigned.expiresAt,
    modelId: unsigned.modelId,
    runId: unsigned.runId,
    threadId: unsigned.threadId,
    nonce,
    ciphertext,
    signature
  };
}

/** Metadata a relay may see. Ciphertext stays opaque; content is never included. */
export function relayView(env: CommandEnvelope): Record<string, unknown> {
  return {
    version: env.version ?? (env.ciphertext ? 2 : 1),
    commandId: env.commandId,
    actorId: env.actorId,
    targetDeviceId: env.targetDeviceId,
    intent: env.intent,
    requestedPrivacy: env.requestedPrivacy,
    expiresAt: env.expiresAt,
    modelId: env.modelId,
    runId: env.runId,
    threadId: env.threadId,
    nonce: env.nonce,
    ciphertext: env.ciphertext,
    signature: env.signature
  };
}

export function verifyEnvelope(
  env: CommandEnvelope,
  secret: string,
  expectedDeviceId: string
): { ok: true } | { ok: false; error: string } {
  if (env.targetDeviceId !== expectedDeviceId) {
    return { ok: false, error: "target_device_mismatch" };
  }
  if (Date.now() > env.expiresAt) {
    return { ok: false, error: "envelope_expired" };
  }
  const expected = signEnvelope(
    {
      commandId: env.commandId,
      actorId: env.actorId,
      targetDeviceId: env.targetDeviceId,
      intent: env.intent,
      content: env.content,
      requestedPrivacy: env.requestedPrivacy,
      expiresAt: env.expiresAt,
      modelId: env.modelId,
      runId: env.runId,
      threadId: env.threadId
    },
    secret
  ).signature;
  if (expected !== env.signature) {
    return { ok: false, error: "bad_signature" };
  }
  return { ok: true };
}

export function openEnvelope(
  raw: unknown,
  opts: {
    token: string;
    expectedDeviceId: string;
    publicKey?: string;
    ecdhPrivateKey?: string;
    peerEcdhPublicKey?: string;
  }
): OpenEnvelopeOk | OpenEnvelopeErr {
  const env = parseEnvelope(raw);
  if (!env) {
    return { ok: false, error: "invalid_envelope" };
  }
  if (env.targetDeviceId !== opts.expectedDeviceId) {
    return { ok: false, error: "target_device_mismatch" };
  }
  if (Date.now() > env.expiresAt) {
    return { ok: false, error: "envelope_expired" };
  }

  if (env.version === 2 || env.ciphertext) {
    if (!env.ciphertext || !env.nonce) {
      return { ok: false, error: "invalid_envelope" };
    }
    if (!opts.publicKey) {
      return { ok: false, error: "missing_client_key" };
    }
    if (!opts.ecdhPrivateKey || !opts.peerEcdhPublicKey) {
      return { ok: false, error: "missing_ecdh_key" };
    }
    const canonical = canonicalizeEnvelopeV2({
      commandId: env.commandId,
      actorId: env.actorId,
      targetDeviceId: env.targetDeviceId,
      intent: env.intent,
      expiresAt: env.expiresAt,
      requestedPrivacy: env.requestedPrivacy,
      modelId: env.modelId,
      runId: env.runId,
      threadId: env.threadId,
      nonce: env.nonce,
      ciphertext: env.ciphertext
    });
    if (
      !verifyEd25519(
        Buffer.from(canonical, "utf8"),
        env.signature,
        opts.publicKey
      )
    ) {
      return { ok: false, error: "bad_signature" };
    }
    try {
      const shared = x25519SharedSecret(
        opts.ecdhPrivateKey,
        opts.peerEcdhPublicKey
      );
      const plain = decryptAesGcm(
        env.ciphertext,
        env.nonce,
        deriveEnvelopeKeyFromShared(shared)
      );
      const content = JSON.parse(plain.toString("utf8")) as ContentPart[];
      if (!Array.isArray(content)) {
        return { ok: false, error: "invalid_envelope" };
      }
      return {
        ok: true,
        envelope: {
          ...env,
          version: 2,
          content
        }
      };
    } catch {
      return { ok: false, error: "decrypt_failed" };
    }
  }

  if (opts.publicKey && opts.peerEcdhPublicKey) {
    return { ok: false, error: "v2_required" };
  }
  const hmac = verifyEnvelope(env, opts.token, opts.expectedDeviceId);
  if (!hmac.ok) return hmac;
  return { ok: true, envelope: env };
}

export function parseEnvelope(raw: unknown): CommandEnvelope | null {
  if (!raw || typeof raw !== "object") return null;
  const o = raw as Record<string, unknown>;
  if (
    typeof o["commandId"] !== "string" &&
    typeof o["command_id"] !== "string"
  ) {
    return null;
  }
  const commandId = String(o["commandId"] ?? o["command_id"]);
  const actorId = String(o["actorId"] ?? o["actor_id"] ?? "");
  const targetDeviceId = String(o["targetDeviceId"] ?? o["target_device_id"] ?? "");
  const intent = String(o["intent"] ?? "");
  const requestedPrivacy = String(
    o["requestedPrivacy"] ?? o["requested_privacy"] ?? "local_only"
  ) as PrivacyMode;
  const expiresAt = Number(o["expiresAt"] ?? o["expires_at"] ?? 0);
  const signature = String(o["signature"] ?? "");
  const content = Array.isArray(o["content"]) ? (o["content"] as ContentPart[]) : [];
  const modelIdRaw = o["modelId"] ?? o["model_id"];
  const runIdRaw = o["runId"] ?? o["run_id"];
  const threadId = o["threadId"] ?? o["thread_id"];
  const modelId =
    typeof modelIdRaw === "string" && modelIdRaw ? modelIdRaw : undefined;
  const runId =
    typeof runIdRaw === "string" && runIdRaw ? runIdRaw : undefined;
  const ciphertext =
    typeof o["ciphertext"] === "string" && o["ciphertext"] ? o["ciphertext"] : undefined;
  const nonce = typeof o["nonce"] === "string" && o["nonce"] ? o["nonce"] : undefined;
  const version: 1 | 2 = o["version"] === 2 || ciphertext ? 2 : 1;
  if (!commandId || !actorId || !targetDeviceId || !intent || !signature) {
    return null;
  }
  if (version === 2 && (!ciphertext || !nonce)) {
    return null;
  }
  return {
    version,
    commandId,
    actorId,
    targetDeviceId,
    intent,
    content,
    requestedPrivacy,
    expiresAt,
    modelId,
    runId,
    threadId: typeof threadId === "string" ? threadId : undefined,
    signature,
    nonce,
    ciphertext
  };
}
