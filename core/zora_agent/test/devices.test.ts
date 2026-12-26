import { afterEach, beforeEach, describe, expect, test } from "bun:test";
import fs from "fs";
import os from "os";
import path from "path";
import {
  handleDeviceCommand,
  noteSocketOpen,
  resetPairingState,
  resetPresence,
  setIdentityDir,
  signEnvelope,
  startPairing
} from "../src/devices";
import type { ZoraCommand } from "../src/events/protocol";

function cmd(
  type: ZoraCommand["type"],
  payload: unknown,
  actor = "phone_1"
): ZoraCommand {
  return {
    command_id: `cmd_${type}`,
    type,
    created_at: Date.now(),
    actor_id: actor,
    target_device_id: "node",
    payload
  };
}

describe("device command handler", () => {
  let tmp: string;

  beforeEach(() => {
    tmp = fs.mkdtempSync(path.join(os.tmpdir(), "zora-devcmd-"));
    setIdentityDir(tmp);
    resetPairingState();
  });

  afterEach(() => {
    resetPairingState();
    resetPresence();
    setIdentityDir(null);
    if (fs.existsSync(tmp)) fs.rmSync(tmp, { recursive: true, force: true });
  });

  function localWs() {
    const ws = { remoteAddress: "127.0.0.1", id: "local" };
    noteSocketOpen(ws);
    return ws;
  }

  function lanWs() {
    const ws = { remoteAddress: "203.0.113.10", id: "lan" };
    noteSocketOpen(ws);
    return ws;
  }

  test("pair then signed run.create is accepted as remote", () => {
    const sent: Array<Record<string, unknown>> = [];
    const broadcasts: Array<Record<string, unknown>> = [];
    const runs: Array<Record<string, unknown>> = [];
    const ws = { id: "phone" };
    const deps = {
      send: (_ws: unknown, event: Record<string, unknown>) => {
        sent.push(event);
      },
      broadcast: (event: Record<string, unknown>) => {
        broadcasts.push(event);
      },
      createRemoteRun: (args: Record<string, unknown>) => {
        runs.push(args);
      }
    };

    const offer = startPairing();
    handleDeviceCommand(
      ws,
      cmd("device.pair", {
        code: offer.code,
        client_id: "phone_1",
        client_name: "iPhone"
      }),
      deps
    );

    const paired = sent.find((e) => e["type"] === "device.paired") as {
      payload: { ok: boolean; token: string; device_id: string };
    };
    expect(paired.payload.ok).toBe(true);
    expect(broadcasts.some((e) => e["type"] === "device.list_response")).toBe(
      true
    );

    const env = signEnvelope(
      {
        commandId: "cmd_1",
        actorId: "phone_1",
        targetDeviceId: paired.payload.device_id,
        intent: "run.create",
        threadId: crypto.randomUUID(),
        runId: crypto.randomUUID(),
        content: [{ type: "text", text: "截图" }],
        requestedPrivacy: "local_only",
        expiresAt: Date.now() + 60_000
      },
      paired.payload.token
    );

    sent.length = 0;
    handleDeviceCommand(ws, cmd("device.command", env), deps);
    expect(runs).toHaveLength(1);
    expect(runs[0]?.["actorId"]).toBe("phone_1");
    expect(runs[0]?.["privacyMode"]).toBe("local_only");
    expect(sent[0]).toMatchObject({
      type: "command.ack", seq: 0, scope: "remote",
      payload: {
        command_id: env.commandId, command_type: "run.create",
        run_id: env.runId, thread_id: env.threadId
      }
    });
    expect(sent.some((e) => e["type"] === "device.command_accepted")).toBe(true);
    const uncertain = signEnvelope({
      ...env, commandId: "uncertain", runId: crypto.randomUUID()
    }, paired.payload.token);
    sent.length = 0;
    handleDeviceCommand(ws, cmd("device.command", uncertain), {
      ...deps,
      createRemoteRun: () => { throw new Error("unclassified failure"); }
    });
    expect(sent).toHaveLength(1);
    expect(sent[0]).toMatchObject({
      type: "error", seq: 0,
      payload: {
        command_id: "uncertain", command_type: "run.create",
        run_id: uncertain.runId, thread_id: uncertain.threadId,
        code: "COMMAND_OUTCOME_UNKNOWN"
      }
    });
  });

  test("rejects a tampered CommandEnvelope", () => {
    const sent: Array<Record<string, unknown>> = [];
    const ws = { id: "phone" };
    const deps = {
      send: (_ws: unknown, event: Record<string, unknown>) => {
        sent.push(event);
      },
      createRemoteRun: () => {
        throw new Error("should not run");
      }
    };

    const offer = startPairing();
    handleDeviceCommand(
      ws,
      cmd("device.pair", {
        code: offer.code,
        client_id: "phone_1",
        client_name: "iPhone"
      }),
      deps
    );
    const paired = sent.find((e) => e["type"] === "device.paired") as {
      payload: { token: string; device_id: string };
    };
    const env = signEnvelope(
      {
        commandId: "cmd_1",
        actorId: "phone_1",
        targetDeviceId: paired.payload.device_id,
        intent: "run.create",
        threadId: crypto.randomUUID(),
        runId: crypto.randomUUID(),
        content: [{ type: "text", text: "截图" }],
        requestedPrivacy: "local_only",
        expiresAt: Date.now() + 60_000
      },
      paired.payload.token
    );

    sent.length = 0;
    handleDeviceCommand(
      ws,
      cmd("device.command", {
        ...env,
        content: [{ type: "text", text: "rm -rf /" }]
      }),
      deps
    );
    expect(
      sent.some(
        (e) =>
          e["type"] === "device.command_rejected" &&
          (e["payload"] as { error: string }).error === "bad_signature"
      )
    ).toBe(true);
  });

  test("LAN client cannot start pairing", () => {
    const sent: Array<Record<string, unknown>> = [];
    handleDeviceCommand(lanWs(), cmd("device.pairing.start", {}), {
      send: (_ws, event) => sent.push(event),
      createRemoteRun: () => {
        throw new Error("should not run");
      }
    });
    expect(sent[0]?.["type"]).toBe("device.error");
    expect((sent[0]?.["payload"] as { error: string }).error).toBe(
      "local_admin_required"
    );
  });

  test("loopback client can start pairing", () => {
    const sent: Array<Record<string, unknown>> = [];
    handleDeviceCommand(localWs(), cmd("device.pairing.start", {}), {
      send: (_ws, event) => sent.push(event),
      createRemoteRun: () => {
        throw new Error("should not run");
      }
    });
    expect(sent[0]?.["type"]).toBe("device.pairing_started");
    expect((sent[0]?.["payload"] as { code: string }).code).toMatch(/^\d{6}$/);
  });

  test("signed modelId is forwarded and replays do not re-run", () => {
    const sent: Array<Record<string, unknown>> = [];
    const runs: Array<Record<string, unknown>> = [];
    const ws = { id: "phone" };
    const deps = {
      send: (_ws: unknown, event: Record<string, unknown>) => {
        sent.push(event);
      },
      createRemoteRun: (args: Record<string, unknown>) => {
        runs.push(args);
      }
    };

    const offer = startPairing();
    handleDeviceCommand(
      ws,
      cmd("device.pair", {
        code: offer.code,
        client_id: "phone_1",
        client_name: "iPhone"
      }),
      deps
    );
    const paired = sent.find((e) => e["type"] === "device.paired") as {
      payload: { token: string; device_id: string };
    };
    const env = signEnvelope(
      {
        commandId: "cmd_repeat",
        actorId: "phone_1",
        targetDeviceId: paired.payload.device_id,
        intent: "run.create",
        threadId: crypto.randomUUID(),
        runId: crypto.randomUUID(),
        content: [{ type: "text", text: "hi" }],
        requestedPrivacy: "allow_cloud",
        expiresAt: Date.now() + 60_000,
        modelId: "model_gpt"
      },
      paired.payload.token
    );

    handleDeviceCommand(ws, cmd("device.command", { ...env, threadId: crypto.randomUUID() }), deps);
    expect(sent.at(-2)).toMatchObject({
      type: "error", seq: 0,
      payload: { command_id: env.commandId, command_type: "run.create", code: "BAD_SIGNATURE" }
    });
    expect(sent.at(-1)).toMatchObject({
      type: "device.command_rejected",
      payload: { command_type: "device.command", error: "bad_signature", run_id: env.runId }
    });
    const blank = signEnvelope(
      { ...env, commandId: "cmd_blank", runId: "   " },
      paired.payload.token
    );
    handleDeviceCommand(ws, cmd("device.command", blank), deps);
    expect(sent.at(-1)).toMatchObject({
      type: "device.command_rejected",
      payload: { command_id: "cmd_blank", error: "invalid_run_id" }
    });
    expect(runs).toHaveLength(0);

    sent.length = 0;
    handleDeviceCommand(ws, cmd("device.command", env), deps);
    handleDeviceCommand(ws, cmd("device.command", env), deps);
    expect(runs).toHaveLength(1);
    expect(runs[0]?.["modelId"]).toBe("model_gpt");
    expect(runs[0]?.["runId"]).toBe(env.runId);
    expect(runs[0]?.["threadId"]).toBe(env.threadId);
    expect(runs[0]?.["privacyMode"]).toBe("allow_cloud");
    expect(sent.filter((e) => e["type"] === "device.command_accepted")).toHaveLength(
      2
    );
    expect(sent.filter(e => e["type"] === "command.ack")).toHaveLength(2);
  });

  test("unknown pairing token fails hello", () => {
    const sent: Array<Record<string, unknown>> = [];
    handleDeviceCommand(
      {},
      cmd("device.hello", { token: "nope", client_id: "phone_1" }),
      {
        send: (_ws, event) => sent.push(event),
        createRemoteRun: () => undefined
      }
    );
    expect(sent[0]?.["type"]).toBe("device.hello_ok");
    expect((sent[0]?.["payload"] as { ok: boolean }).ok).toBe(false);
  });
});
