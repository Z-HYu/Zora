import {
  commandAck,
  ContentPartSchema,
  DomainIdSchema,
  PrivacyModeSchema,
  RUNTIME_CAPABILITIES,
  type ContentPart,
  type PrivacyMode,
  type ZoraCommand
} from "../events/protocol";
import { isLocalAdmin } from "./access";
import { openEnvelope, parseEnvelope } from "./envelope";
import { loadOrCreateIdentity } from "./identity";
import {
  findClientById,
  findClientByToken,
  pairClient,
  revokeClient,
  startPairing
} from "./pairing";
import {
  closeSockets,
  forgetClientSockets,
  identifySocket,
  listDevices
} from "./presence";
import { recallCommand, rememberCommand } from "./replay";

export interface DeviceCommandDeps {
  createRemoteRun: (args: {
    actorId: string;
    input: ContentPart[];
    privacyMode: PrivacyMode;
    runId: string;
    threadId: string;
    modelId?: string;
    ws: unknown;
  }) => void;
  send: (ws: unknown, event: Record<string, unknown>) => void;
  /** Fan-out so the Node UI sees pairing / presence changes. */
  broadcast?: (event: Record<string, unknown>) => void;
}

function event(type: string, payload: unknown) {
  return {
    schema_version: "zora.event.v1",
    event_id: crypto.randomUUID(),
    type,
    seq: 0,
    created_at: Date.now(),
    source: "system",
    scope: "remote",
    payload
  };
}

export function handleDeviceCommand(
  ws: unknown,
  cmd: ZoraCommand,
  deps: DeviceCommandDeps
): boolean {
  const { type, payload } = cmd;
  if (!type.startsWith("device.")) return false;

  try {
    switch (type) {
      case "device.list": {
        deps.send(ws, event("device.list_response", listDevices()));
        return true;
      }
      case "device.pairing.start": {
        if (!isLocalAdmin(ws)) {
          deps.send(
            ws,
            event("device.error", { error: "local_admin_required" })
          );
          return true;
        }
        deps.send(ws, event("device.pairing_started", startPairing()));
        return true;
      }
      case "device.pair": {
        const code = String(payload.code ?? "");
        const clientId = String(payload.client_id ?? payload.clientId ?? "");
        const name = String(payload.client_name ?? payload.name ?? "Control");
        const clientPublicKey = String(
          payload.client_public_key ?? payload.clientPublicKey ?? ""
        );
        const clientEcdhPublicKey = String(
          payload.client_ecdh_public_key ?? payload.clientEcdhPublicKey ?? ""
        );
        if (!code || !clientId) {
          throw new Error("code and client_id required");
        }
        const result = pairClient(
          code,
          clientId,
          name,
          clientPublicKey || undefined,
          clientEcdhPublicKey || undefined
        );
        identifySocket(ws, {
          kind: "paired",
          clientId: result.client.clientId,
          name: result.client.name
        });
        const node = loadOrCreateIdentity();
        const envelopeVersion =
          clientPublicKey && clientEcdhPublicKey ? 2 : 1;
        deps.send(
          ws,
          event("device.paired", {
            ok: true,
            token: result.client.token,
            client_id: result.client.clientId,
            device_id: result.deviceId,
            name: result.nodeName,
            url: result.url,
            node_public_key: node.publicKey,
            node_ecdh_public_key: node.ecdhPublicKey,
            envelope_version: envelopeVersion,
            capabilities: RUNTIME_CAPABILITIES
          })
        );
        deps.broadcast?.(event("device.list_response", listDevices()));
        return true;
      }
      case "device.hello": {
        const token = String(payload.token ?? "");
        const client = findClientByToken(token);
        if (!client) {
          deps.send(
            ws,
            event("device.hello_ok", { ok: false, error: "unknown_token" })
          );
          return true;
        }
        identifySocket(ws, {
          kind: "paired",
          clientId: client.clientId,
          name: client.name
        });
        const node = loadOrCreateIdentity();
        deps.send(
          ws,
          event("device.hello_ok", {
            ok: true,
            client_id: client.clientId,
            device_id: node.deviceId,
            name: node.name,
            capabilities: RUNTIME_CAPABILITIES
          })
        );
        deps.broadcast?.(event("device.list_response", listDevices()));
        return true;
      }
      case "device.revoke": {
        if (!isLocalAdmin(ws)) {
          deps.send(
            ws,
            event("device.error", { error: "local_admin_required" })
          );
          return true;
        }
        const clientId = String(payload.client_id ?? payload.clientId ?? "");
        const ok = clientId ? revokeClient(clientId) : false;
        if (clientId) {
          closeSockets(forgetClientSockets(clientId));
        }
        deps.send(ws, event("device.revoked", { ok, client_id: clientId }));
        deps.broadcast?.(event("device.list_response", listDevices()));
        return true;
      }
      case "device.command": {
        const raw = payload?.envelope ?? payload;
        const preview = parseEnvelope(raw);
        const target = {
          command_id: preview?.commandId ?? cmd.command_id,
          command_type: "run.create",
          run_id: DomainIdSchema.safeParse(preview?.runId).data,
          thread_id: DomainIdSchema.safeParse(preview?.threadId).data
        };
        const reject = (error: string) => {
          deps.send(ws, event("error", { ...target, code: error.toUpperCase(), message: error }));
          // Retain the existing wire response for clients predating command.ack.
          deps.send(ws, event("device.command_rejected", {
            command_id: preview?.commandId ?? cmd.command_id,
            command_type: type,
            run_id: preview?.runId,
            thread_id: preview?.threadId,
            error
          }));
          return true;
        };
        const accepted = (legacy: Record<string, unknown>) => {
          // A cached acceptance belongs to the original signed request. Never
          // copy IDs from a second envelope that reused the same command ID.
          const body = legacy["payload"] as Record<string, unknown>;
          deps.send(ws, commandAck({
            command_id: preview!.commandId, command_type: "run.create",
            run_id: DomainIdSchema.parse(body["run_id"]),
            thread_id: DomainIdSchema.parse(body["thread_id"])
          }, "remote"));
          deps.send(ws, legacy);
          return true;
        };
        if (!preview) return reject("invalid_envelope");
        const client = findClientById(preview.actorId);
        if (!client?.token) return reject("not_paired");
        const node = loadOrCreateIdentity();
        const opened = openEnvelope(raw, {
          token: client.token,
          expectedDeviceId: node.deviceId,
          publicKey: client.publicKey,
          ecdhPrivateKey: node.ecdhPrivateKey,
          peerEcdhPublicKey: client.ecdhPublicKey
        });
        const prior = recallCommand(preview.actorId, preview.commandId);
        if (prior && (opened.ok || opened.error === "envelope_expired")) {
          return accepted(prior);
        }
        if (!opened.ok) return reject(opened.error);
        const env = opened.envelope;
        if (env.intent !== "run.create") return reject("unsupported_intent");
        const runId = DomainIdSchema.safeParse(env.runId);
        const threadId = DomainIdSchema.safeParse(env.threadId);
        if (!runId.success) return reject("invalid_run_id");
        if (!threadId.success) return reject("invalid_thread_id");
        const input = ContentPartSchema.array().min(1).safeParse(env.content);
        if (!input.success || !PrivacyModeSchema.safeParse(env.requestedPrivacy).success) {
          return reject("invalid_input");
        }
        try {
          deps.createRemoteRun({
            actorId: env.actorId,
            input: input.data,
            privacyMode: env.requestedPrivacy,
            runId: runId.data,
            threadId: threadId.data,
            modelId: env.modelId,
            ws
          });
        } catch (err) {
          const message = err instanceof Error ? err.message : "";
          if (message === "THREAD_BUSY" || message === "RUN_ALREADY_EXISTS") return reject(message);
          throw err;
        }
        const receipt = event("device.command_accepted", {
          command_id: env.commandId,
          intent: env.intent,
          run_id: env.runId,
          thread_id: env.threadId,
          model_id: env.modelId
        });
        rememberCommand(env.actorId, env.commandId, env.expiresAt, receipt);
        return accepted(receipt);
      }
      default:
        deps.send(ws, event("error", { code: "UNKNOWN_DEVICE_COMMAND", type }));
        return true;
    }
  } catch (err) {
    if (type === "device.command") {
      const env = parseEnvelope(payload?.envelope ?? payload);
      deps.send(ws, event("error", {
        command_id: env?.commandId ?? cmd.command_id, command_type: "run.create",
        run_id: DomainIdSchema.safeParse(env?.runId).data,
        thread_id: DomainIdSchema.safeParse(env?.threadId).data,
        code: "COMMAND_OUTCOME_UNKNOWN", message: "Could not verify command outcome"
      }));
      return true;
    }
    const message = err instanceof Error ? err.message : String(err);
    deps.send(ws, event("device.error", { error: message }));
    return true;
  }
}
