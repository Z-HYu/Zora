import { RUNTIME_CAPABILITIES, type ContentPart, type PrivacyMode, type ZoraCommand } from "../events/protocol";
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
  listDevices,
  socketIdentity
} from "./presence";
import { recallCommand, rememberCommand } from "./replay";

export interface DeviceCommandDeps {
  createRemoteRun: (args: {
    actorId: string;
    input: ContentPart[];
    privacyMode: PrivacyMode;
    runId?: string;
    modelId?: string;
    ws: unknown;
  }) => void;
  send: (ws: unknown, event: Record<string, unknown>) => void;
  /** Fan-out so the Node UI sees pairing / presence changes. */
  broadcast?: (event: Record<string, unknown>) => void;
}

function parseCommandMeta(raw: unknown): { actorId: string; commandId: string } | null {
  const env = parseEnvelope(raw);
  if (!env) return null;
  return { actorId: env.actorId, commandId: env.commandId };
}

function event(type: string, payload: unknown) {
  return {
    schema_version: "zora.event.v1",
    event_id: `evt_dev_${Date.now()}`,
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
        const raw = payload.envelope ?? payload;
        const preview = parseCommandMeta(raw);
        const client = preview
          ? findClientById(preview.actorId)
          : null;
        const sock = socketIdentity(ws);
        const token =
          client?.token ??
          (sock?.kind === "paired"
            ? findClientById(sock.clientId ?? "")?.token
            : null);
        if (!client || !token || !preview) {
          deps.send(
            ws,
            event("device.command_rejected", {
              error: preview ? "not_paired" : "invalid_envelope"
            })
          );
          return true;
        }
        const node = loadOrCreateIdentity();
        const opened = openEnvelope(raw, {
          token,
          expectedDeviceId: node.deviceId,
          publicKey: client.publicKey,
          ecdhPrivateKey: node.ecdhPrivateKey,
          peerEcdhPublicKey: client.ecdhPublicKey
        });
        const prior = recallCommand(preview.actorId, preview.commandId);
        if (opened.ok && prior) {
          deps.send(ws, prior);
          return true;
        }
        if (!opened.ok) {
          if (opened.error === "envelope_expired" && prior) {
            deps.send(ws, prior);
            return true;
          }
          deps.send(
            ws,
            event("device.command_rejected", { error: opened.error })
          );
          return true;
        }
        const env = opened.envelope;
        if (env.intent !== "run.create") {
          deps.send(
            ws,
            event("device.command_rejected", { error: "unsupported_intent" })
          );
          return true;
        }
        if (env.runId !== undefined && !env.runId.trim()) {
          deps.send(ws, event("device.command_rejected", {
            command_id: env.commandId, error: "invalid_run_id"
          }));
          return true;
        }
        deps.createRemoteRun({
          actorId: env.actorId,
          input: env.content,
          privacyMode: env.requestedPrivacy,
          runId: env.runId,
          modelId: env.modelId,
          ws
        });
        const accepted = event("device.command_accepted", {
          command_id: env.commandId,
          intent: env.intent,
          run_id: env.runId,
          model_id: env.modelId
        });
        rememberCommand(env.actorId, env.commandId, env.expiresAt, accepted);
        deps.send(ws, accepted);
        return true;
      }
      default:
        deps.send(ws, event("error", { code: "UNKNOWN_DEVICE_COMMAND", type }));
        return true;
    }
  } catch (err) {
    const message = err instanceof Error ? err.message : String(err);
    deps.send(ws, event("device.error", { error: message }));
    return true;
  }
}
