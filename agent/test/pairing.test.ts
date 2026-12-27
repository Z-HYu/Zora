import { afterEach, beforeEach, describe, expect, test } from "bun:test";
import { withLocale } from "../src/i18n/locale";
import fs from "fs";
import os from "os";
import path from "path";
import {
  canonicalizeEnvelope,
  findClientByToken,
  loadOrCreateIdentity,
  pairClient,
  parseEnvelope,
  resetPairingState,
  setIdentityDir,
  signEnvelope,
  startPairing,
  verifyEnvelope
} from "../src/devices";

describe("device identity, pairing, envelope", () => {
  let tmp: string;

  beforeEach(() => {
    tmp = fs.mkdtempSync(path.join(os.tmpdir(), "zora-dev-"));
    setIdentityDir(tmp);
    resetPairingState();
  });

  afterEach(() => {
    resetPairingState();
    setIdentityDir(null);
    if (fs.existsSync(tmp)) fs.rmSync(tmp, { recursive: true, force: true });
  });

  test("creates a stable identity on disk", () => {
    const a = loadOrCreateIdentity();
    const b = loadOrCreateIdentity();
    expect(a.deviceId).toBe(b.deviceId);
    expect(a.pairingSecret.length).toBeGreaterThan(16);
    expect(a.ecdhPublicKey.length).toBe(64);
    expect(a.ecdhPrivateKey.length).toBe(64);
    expect(fs.existsSync(path.join(tmp, "device-identity.json"))).toBe(true);
  });

  test("pairing code is required and single-use", () => {
    const offer = startPairing();
    expect(offer.code).toMatch(/^\d{6}$/);
    expect(offer.qrPayload).toContain(offer.url);

    const first = pairClient(offer.code, "phone_1", "iPhone");
    expect(first.client.token.length).toBeGreaterThan(16);
    expect(findClientByToken(first.client.token)?.name).toBe("iPhone");

    const replay = () => pairClient(offer.code, "phone_2", "Pixel");
    expect(() => withLocale("en", replay)).toThrow("No active pairing session");
    expect(() => withLocale("zh", replay)).toThrow("当前没有进行中的配对会话");
  });

  test("rejects a wrong pairing code", () => {
    const { code } = startPairing();
    const wrong = () => pairClient(code === "000000" ? "000001" : "000000", "phone_1", "iPhone");
    expect(() => withLocale("en", wrong)).toThrow("Invalid pairing code");
    expect(() => withLocale("zh", wrong)).toThrow("配对码无效");
  });

  test("CommandEnvelope HMAC verifies and rejects tampering", () => {
    const offer = startPairing();
    const paired = pairClient(offer.code, "phone_1", "iPhone");
    const unsigned = {
      commandId: "cmd_1",
      actorId: paired.client.clientId,
      targetDeviceId: paired.deviceId,
      intent: "run.create",
      content: [{ type: "text" as const, text: "截图" }],
      requestedPrivacy: "local_only" as const,
      expiresAt: Date.now() + 60_000
    };
    const env = signEnvelope(unsigned, paired.client.token);
    expect(verifyEnvelope(env, paired.client.token, paired.deviceId)).toEqual({
      ok: true
    });
    expect(
      verifyEnvelope(
        { ...env, content: [{ type: "text", text: "tampered" }] },
        paired.client.token,
        paired.deviceId
      )
    ).toEqual({ ok: false, error: "bad_signature" });
    expect(
      verifyEnvelope(env, paired.client.token, "node_other")
    ).toEqual({ ok: false, error: "target_device_mismatch" });
    const expired = signEnvelope(
      { ...unsigned, expiresAt: Date.now() - 1 },
      paired.client.token
    );
    expect(verifyEnvelope(expired, paired.client.token, paired.deviceId)).toEqual({
      ok: false,
      error: "envelope_expired"
    });
    expect(parseEnvelope(env)?.actorId).toBe("phone_1");
  });

  test("canonicalize is a stable newline join (Flutter must match)", () => {
    const unsigned = {
      commandId: "cmd_1",
      actorId: "phone_1",
      targetDeviceId: "node_abc",
      intent: "run.create",
      content: [{ type: "text" as const, text: "截图" }],
      requestedPrivacy: "local_only" as const,
      expiresAt: 1_700_000_000_000
    };
    expect(canonicalizeEnvelope(unsigned)).toBe(
      'cmd_1\nphone_1\nnode_abc\nrun.create\n1700000000000\nlocal_only\n\n\n\n[{"type":"text","text":"截图"}]'
    );
    expect(signEnvelope(unsigned, "test-secret").signature).toBe(
      "e997ce58fae627ebb4ec3b94d64af51f0ef7197bc9f88390961fbfcf8a1f69f7"
    );
  });
});
