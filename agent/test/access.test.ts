import { afterEach, beforeEach, describe, expect, test } from "bun:test";
import fs from "fs";
import os from "os";
import path from "path";
import {
  isHostLocalAddress,
  isLoopbackAddress,
  setHostLocalAddressesForTest
} from "../src/host";
import {
  authorizeWsCommand,
  forgetClientSockets,
  identifySocket,
  isAuthorizedSubscriber,
  noteSocketOpen,
  pairClient,
  resetPairingState,
  resetPresence,
  revokeClient,
  setIdentityDir,
  startPairing
} from "../src/devices";

describe("host-local addresses", () => {
  afterEach(() => setHostLocalAddressesForTest(null));

  test("loopback is always local", () => {
    expect(isLoopbackAddress("127.0.0.1")).toBe(true);
    expect(isLoopbackAddress("::1")).toBe(true);
    expect(isLoopbackAddress("::ffff:127.0.0.1")).toBe(true);
    expect(isHostLocalAddress("127.0.0.1")).toBe(true);
  });

  test("LAN peers are not host-local", () => {
    setHostLocalAddressesForTest(["192.168.1.5"]);
    expect(isHostLocalAddress("192.168.1.5")).toBe(true);
    expect(isHostLocalAddress("192.168.1.9")).toBe(false);
    expect(isHostLocalAddress("203.0.113.10")).toBe(false);
  });
});

describe("command authorization", () => {
  let tmp: string;

  beforeEach(() => {
    tmp = fs.mkdtempSync(path.join(os.tmpdir(), "zora-access-"));
    setIdentityDir(tmp);
    resetPairingState();
  });

  afterEach(() => {
    resetPresence();
    resetPairingState();
    setIdentityDir(null);
    setHostLocalAddressesForTest(null);
    if (fs.existsSync(tmp)) fs.rmSync(tmp, { recursive: true, force: true });
  });

  function open(addr: string) {
    const ws = { remoteAddress: addr };
    noteSocketOpen(ws);
    return ws;
  }

  function pairRemote(ws: unknown, clientId = "phone_1") {
    const offer = startPairing();
    pairClient(offer.code, clientId, "iPhone");
    identifySocket(ws, { kind: "paired", clientId });
  }

  test("pairing.start is local-admin only", () => {
    const local = open("127.0.0.1");
    const remote = open("203.0.113.10");
    expect(authorizeWsCommand(local, "device.pairing.start")).toEqual({
      ok: true
    });
    expect(authorizeWsCommand(remote, "device.pairing.start")).toEqual({
      ok: false,
      error: "not_authenticated"
    });
  });

  test("run.create is rejected for unpaired and paired remotes", () => {
    const remote = open("203.0.113.10");
    expect(authorizeWsCommand(remote, "run.create")).toEqual({
      ok: false,
      error: "not_authenticated"
    });
    pairRemote(remote);
    expect(authorizeWsCommand(remote, "run.create")).toEqual({
      ok: false,
      error: "use_device_command"
    });
    expect(authorizeWsCommand(remote, "device.command")).toEqual({ ok: true });
    expect(authorizeWsCommand(open("127.0.0.1"), "run.create")).toEqual({
      ok: true
    });
  });

  test("device.pair stays public", () => {
    expect(authorizeWsCommand(open("203.0.113.10"), "device.pair")).toEqual({
      ok: true
    });
  });

  test("kill switch and audit export are local-admin only", () => {
    const local = open("127.0.0.1");
    const remote = open("203.0.113.10");
    expect(authorizeWsCommand(local, "security.kill")).toEqual({ ok: true });
    expect(authorizeWsCommand(remote, "security.kill")).toEqual({
      ok: false,
      error: "not_authenticated"
    });
    pairRemote(remote);
    expect(authorizeWsCommand(remote, "security.kill")).toEqual({
      ok: false,
      error: "local_admin_required"
    });
    expect(authorizeWsCommand(remote, "security.status")).toEqual({ ok: true });
    expect(authorizeWsCommand(remote, "audit.export")).toEqual({
      ok: false,
      error: "local_admin_required"
    });
  });

  test("unauthenticated sockets are not event subscribers", () => {
    const local = open("127.0.0.1");
    const lan = open("203.0.113.10");
    expect(isAuthorizedSubscriber(local)).toBe(true);
    expect(isAuthorizedSubscriber(lan)).toBe(false);
    pairRemote(lan);
    expect(isAuthorizedSubscriber(lan)).toBe(true);
  });

  test("revoke drops live paired identity and later auth fails", () => {
    const remote = open("203.0.113.10");
    pairRemote(remote);
    expect(authorizeWsCommand(remote, "run.list")).toEqual({ ok: true });
    expect(authorizeWsCommand(remote, "approval.resolve")).toEqual({ ok: true });
    expect(revokeClient("phone_1")).toBe(true);
    forgetClientSockets("phone_1");
    expect(isAuthorizedSubscriber(remote)).toBe(false);
    expect(authorizeWsCommand(remote, "run.list")).toEqual({
      ok: false,
      error: "not_authenticated"
    });
    expect(authorizeWsCommand(remote, "approval.resolve")).toEqual({
      ok: false,
      error: "not_authenticated"
    });
    expect(authorizeWsCommand(remote, "thread.delete")).toEqual({
      ok: false,
      error: "not_authenticated"
    });
  });
});
