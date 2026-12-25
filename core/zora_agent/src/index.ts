import { managementRequest, SELF_MANAGEMENT } from "./skills/selfManagementIntent";
import { captureInterruptedHistory } from "./tools/historyScope";
import { expireHistoryApprovals } from "./tools/selfManagement";
import { skillCommand } from "./skills/commands";
import { selectionSchema, type SkillSelection } from "./skills/matcher";
import { spawn } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { resolveArtifactPath } from "./agent/artifacts";
import { createZoraEvent, RUNTIME_CAPABILITIES, ZoraCommandSchema, type ZoraEvent } from "./events/protocol";
import {
  createCapabilitiesEvent,
  createReplayErrorEvent,
  handleEventsReplay,
  isReplayV2Candidate
} from "./events/replay";
import {
  runRepository,
  eventRepository,
  approvalRepository
} from "./database/repository";
import { modelRouter } from "./models/router";
import { skillRegistry } from "./skills/registry";
import { AgentRunner } from "./agent/runner";
import { EventBus } from "./agent/events";
import { runStore } from "./agent/store";
import type { ContentPart, PrivacyMode } from "./events/protocol";
import {
  assertLockAvailable,
  currentLock,
  ensureWorkspaceRoot,
  getListenHostname,
  getListenPort,
  lockUrl,
  logger,
  removeAgentLockIfOwner,
  writeAgentLock
} from "./host";
import {
  authorizeWsCommand,
  isAuthorizedSubscriber,
  isLocalAdmin,
  forEachAuthorizedSocket,
  handleDeviceCommand,
  loadOrCreateIdentity,
  noteSocketClose,
  noteSocketOpen
} from "./devices";
import { handleSecurityCommand, redactValue } from "./security";
import { handleMemoryCommand } from "./memory";
import { createPluginHostKey, PluginGateway } from "./plugins/gateway";

const port = getListenPort();
const hostname = getListenHostname();

/** WebSocket bindings for active runs (delivery only; loop state lives in RunStore). */
const runSockets = new Map<string, Set<any>>();
/** All connected Flutter clients — fallback when run binding is missing. */
const allSockets = new Set<any>();

const eventBus = new EventBus();
const runner = new AgentRunner({
  events: eventBus,
  eventDelayMs: 50,
  onHistoryRemoved(ids) {
    for (const id of ids) {
      runSockets.delete(id);
      eventBus.clearSeq(id);
    }
    broadcastJson({
      schema_version: "zora.event.v1", event_id: crypto.randomUUID(), type: "run.history_removed",
      seq: 0, created_at: Date.now(), source: "system", scope: "local", payload: { ids }
    });
  }
});

function deliverEvent(event: ZoraEvent): void {
  if (!event.run_id) return;
  const payload = JSON.stringify(event);
  let delivered = 0;
  forEachAuthorizedSocket((ws) => {
    try {
      (ws as { send: (data: string) => void }).send(payload);
      delivered += 1;
    } catch (err) {
      logger.error("ws", "Failed to send event to client", {
        error: err instanceof Error ? err.message : String(err)
      });
    }
  });
  if (delivered === 0) {
    logger.warn("ws", `No websocket clients for event ${event.type}`, {
      run_id: event.run_id
    });
  }
}

function broadcastJson(evt: Record<string, unknown>): void {
  forEachAuthorizedSocket((client) => sendJson(client, evt));
}

eventBus.subscribe(async (event: ZoraEvent) => {
  deliverEvent(event);
});

function bindSocket(runId: string, ws: any): void {
  let set = runSockets.get(runId);
  if (!set) {
    set = new Set();
    runSockets.set(runId, set);
  }
  set.add(ws);
  allSockets.add(ws);
}

function getNextSeqForRun(runId: string): number {
  return eventRepository.getNextSeq(runId);
}

if (import.meta.main) {
  const workspaceRoot = ensureWorkspaceRoot();
  const existing = assertLockAvailable(undefined, { ignoreSelf: true });
  if (existing) {
    logger.error("server", `Zora Agent already running pid=${existing.pid} at ${existing.url}`);
    process.exit(1);
  }

  logger.info("server", `Starting Zora Agent local server on ${hostname}:${port}`, {
    workspace: workspaceRoot
  });
  if (hostname === "0.0.0.0") {
    logger.warn(
      "server",
      "LAN bind enabled (ZORA_BIND_LAN / ZORA_BIND_HOST). Agent is reachable on all interfaces."
    );
  }

  (async () => {
    try {
      await skillRegistry.scan();
    } catch (e) {
      logger.error("skills", "Error scanning skills", {
        error: e instanceof Error ? e.message : String(e)
      });
    }
  })();

  const plugins = new PluginGateway(createPluginHostKey());
  const server = Bun.serve<{ browser: boolean }>({
    port,
    hostname,
    fetch(req, server) {
      const url = new URL(req.url);
      if (url.pathname === "/health" || url.pathname === "/version") {
        return Response.json(getHealthStatus());
      }
      if (server.upgrade(req, { data: { browser: req.headers.has("origin") } })) {
        return undefined;
      }
      return new Response("Zora Agent WebSocket Server. Please connect via WebSocket.", {
        status: 200
      });
    },
    websocket: {
      open(ws) {
        allSockets.add(ws);
        noteSocketOpen(ws);
        if (isAuthorizedSubscriber(ws)) {
          sendJson(ws, createCapabilitiesEvent() as unknown as Record<string, unknown>);
        }
        logger.info("ws", "Flutter UI Client connected", { clients: allSockets.size });
      },
      message(ws, rawMessage) {
        try {
          allSockets.add(ws);
          const text =
            typeof rawMessage === "string"
              ? rawMessage
              : new TextDecoder().decode(rawMessage);
          const json = JSON.parse(text);

          logger.info("ws", "Received command", summarizeIncomingCommand(json));
          const result = ZoraCommandSchema.safeParse(json);
          if (!result.success) {
            logger.error("ws", "Invalid command payload", {
              error: result.error.message
            });
            ws.send(
              JSON.stringify({
                type: "error",
                payload: {
                  code: "INVALID_COMMAND",
                  message: result.error.message
                }
              })
            );
            return;
          }

          // Plugin traffic has its own authorization and unicast responses.
          if (result.data.type.startsWith("plugin.")) {
            plugins.handle(ws, result.data);
          } else {
            const cmd = result.data;
            void handleCommand(ws, cmd).catch((err: unknown) => {
              logger.error("ws", "Command failed", {
                command_id: cmd.command_id,
                error: err instanceof Error ? err.message : String(err)
              });
              const scope = isLocalAdmin(ws) ? "local" : "remote";
              const message = "Command processing failed";
              const failure = cmd.type === "events.replay" && isReplayV2Candidate(cmd.payload)
                ? createReplayErrorEvent({
                    commandId: cmd.command_id, rawPayload: cmd.payload,
                    code: "INTERNAL_ERROR", message, scope
                  })
                : createZoraEvent("error", 0, {
                    command_id: cmd.command_id, code: "INTERNAL_ERROR", message
                  }, { source: "system", scope });
              sendJson(ws, failure);
            });
          }
        } catch (err: unknown) {
          const message = err instanceof Error ? err.message : "Unknown error";
          logger.error("ws", "Error processing websocket message", { error: message });
          ws.send(
            JSON.stringify({
              type: "error",
              payload: {
                code: "INTERNAL_ERROR",
                message
              }
            })
          );
        }
      },
      close(ws, code) {
        allSockets.delete(ws);
        plugins.close(ws);
        skillRegistry.discard(ws);
        noteSocketClose(ws);
        for (const [runId, set] of runSockets) {
          set.delete(ws);
          if (set.size === 0) runSockets.delete(runId);
        }
        logger.info("ws", "Flutter UI Client disconnected", {
          code,
          clients: allSockets.size
        });
      }
    }
  });

  const boundPort = server.port ?? port;
  const lock = {
    ...currentLock(),
    port: boundPort,
    url: lockUrl(hostname, boundPort)
  };
  writeAgentLock(lock);
  expireHistoryApprovals(getNextSeqForRun);
  captureInterruptedHistory(lock.startedAt);
  logger.info("server", "Agent lock written", { url: lock.url, pid: lock.pid });

  const cleanup = () => removeAgentLockIfOwner(process.pid);
  process.on("exit", cleanup);
  process.on("SIGINT", () => {
    cleanup();
    process.exit(0);
  });
  process.on("SIGTERM", () => {
    cleanup();
    process.exit(0);
  });
}

function summarizeIncomingCommand(json: Record<string, unknown>): Record<string, unknown> {
  const type = String(json["type"] ?? "");
  const payload = (json["payload"] ?? {}) as Record<string, unknown>;
  if (type === "device.command") {
    const env = (payload["envelope"] ?? payload) as Record<string, unknown>;
    return {
      type,
      command_id: json["command_id"],
      actor_id: json["actor_id"],
      envelope: {
        version: env["version"] ?? (env["ciphertext"] ? 2 : 1),
        commandId: env["commandId"] ?? env["command_id"],
        intent: env["intent"],
        hasCiphertext: Boolean(env["ciphertext"]),
        hasContent: Array.isArray(env["content"])
      }
    };
  }
  return redactValue({
    type,
    command_id: json["command_id"],
    actor_id: json["actor_id"]
  });
}

function sendJson(ws: any, event: Record<string, unknown>): void {
  try {
    ws.send(JSON.stringify(event));
  } catch {
    // ignore dead sockets
  }
}

function startCreatedRun(
  ws: any,
  args: {
    skillSelection?: SkillSelection;
    inputParts: ContentPart[];
    privacyMode: PrivacyMode;
    runId?: string;
    threadId?: string;
    modelId?: string;
    actorId?: string;
    remote?: boolean;
  }
): void {
  const node = loadOrCreateIdentity();
  const state = runner.createRun({
    runId: args.runId,
    threadId: args.threadId,
    input: args.inputParts,
    skillSelection: args.skillSelection,
    privacyMode: args.privacyMode,
    modelId: args.modelId,
    deviceId: node.deviceId,
    userId: args.actorId ?? "user_local",
    browser: ws.data?.browser === true,
    remote: args.remote === true
  });

  eventBus.seedSeq(state.id, getNextSeqForRun(state.id));
  bindSocket(state.id, ws);
  allSockets.add(ws);

  logger.info("run", `run.create id=${state.id}`, {
    privacy: args.privacyMode,
    remote: Boolean(args.remote)
  });

  void runner.startRun(state.id).catch(async (err) => {
    logger.error("run", `Run ${state.id} failed`, {
      error: err instanceof Error ? err.message : String(err)
    });
    try {
      await eventBus.publish(
        "run.failed",
        {
          status: "failed",
          error: err instanceof Error ? err.message : String(err)
        },
        { runId: state.id, threadId: state.threadId, source: "system" }
      );
    } catch (publishErr) {
      logger.error("run", "Failed to publish run.failed", {
        error: publishErr instanceof Error ? publishErr.message : String(publishErr)
      });
    }
  });
}

async function handleCommand(ws: any, cmd: { command_id: string; type: string; payload?: any; actor_id?: string; target_device_id?: string }): Promise<void> {
  const { type, payload = {} } = cmd;

  const auth = authorizeWsCommand(ws, type);
  if (!auth.ok) {
    if (type === "events.replay" && isReplayV2Candidate(payload)) {
      sendJson(
        ws,
        createReplayErrorEvent({
          commandId: cmd.command_id,
          rawPayload: payload,
          code: "FORBIDDEN",
          message: auth.error,
          scope: "remote"
        }) as unknown as Record<string, unknown>
      );
      return;
    }
    sendJson(ws, {
      schema_version: "zora.event.v1",
      event_id: `evt_auth_${Date.now()}`,
      type: "error",
      seq: 0,
      created_at: Date.now(),
      source: "system",
      scope: "remote",
      payload: { command_id: cmd.command_id, code: "FORBIDDEN", message: auth.error }
    });
    return;
  }

  if (
    handleDeviceCommand(ws, cmd as import("./events/protocol").ZoraCommand, {
      send: sendJson,
      broadcast: broadcastJson,
      createRemoteRun: ({
        actorId,
        input,
        privacyMode,
        runId,
        modelId,
        ws: client
      }) => {
        startCreatedRun(client, {
          inputParts: input,
          privacyMode,
          runId,
          modelId,
          actorId,
          remote: true
        });
      }
    })
  ) {
    return;
  }

  if (
    handleSecurityCommand(ws, cmd as import("./events/protocol").ZoraCommand, {
      send: sendJson,
      broadcast: broadcastJson
    })
  ) {
    return;
  }

  if (
    handleMemoryCommand(ws, type, payload, {
      send: (client, evt) => sendJson(client, evt as unknown as Record<string, unknown>),
      broadcast: (evt) => broadcastJson(evt as unknown as Record<string, unknown>)
    })
  ) {
    return;
  }

  if (type.startsWith("skill.")) {
    if (ws.data?.browser && type !== "skill.list") {
      sendJson(ws, {schema_version:"zora.event.v1",type:"skill.error",event_id:crypto.randomUUID(),
        seq:0,created_at:Date.now(),source:"system",scope:"local",
        payload:{command_id:cmd.command_id,code:"FORBIDDEN",message:"请通过桌面应用管理技能"}});
      return;
    }
    sendJson(ws, skillCommand(ws,type,payload,cmd.command_id, () => broadcastJson({
      schema_version: "zora.event.v1", event_id: crypto.randomUUID(), type: "skill.changed",
      seq: 0, created_at: Date.now(), source: "system", scope: "local", payload: {}
    })));
    return;
  }

  switch (type) {
    case "run.list": {
      const list = runRepository.getRuns();
      ws.send(
        JSON.stringify({
          schema_version: "zora.event.v1",
          event_id: `evt_list_${Date.now()}`,
          type: "run.list_response",
          seq: 0,
          created_at: Date.now(),
          source: "system",
          scope: "local",
          payload: { runs: list }
        })
      );
      break;
    }

    case "run.delete": {
      const runId = String(payload.run_id ?? payload.id ?? "");
      if (!runId) {
        ws.send(
          JSON.stringify({
            schema_version: "zora.event.v1",
            event_id: `evt_run_del_${Date.now()}`,
            type: "run.delete_response",
            seq: 0,
            created_at: Date.now(),
            source: "system",
            scope: "local",
            payload: {
              ok: false,
              error: { code: "INVALID_INPUT", message: "run_id required" }
            }
          })
        );
        break;
      }
      const deleted = runner.deleteRun(runId);
      // Broadcast updated list to all clients
      const list = runRepository.getRuns();
      const listMsg = JSON.stringify({
        schema_version: "zora.event.v1",
        event_id: `evt_list_${Date.now()}`,
        type: "run.list_response",
        seq: 0,
        created_at: Date.now(),
        source: "system",
        scope: "local",
        payload: { runs: list }
      });
      forEachAuthorizedSocket((client) => {
        try {
          (client as { send: (data: string) => void }).send(listMsg);
        } catch {
          // ignore dead sockets
        }
      });
      ws.send(
        JSON.stringify({
          schema_version: "zora.event.v1",
          event_id: `evt_run_del_${Date.now()}`,
          type: "run.delete_response",
          seq: 0,
          created_at: Date.now(),
          source: "system",
          scope: "local",
          payload: { ok: deleted, run_id: runId }
        })
      );
      break;
    }

    case "system.capabilities": {
      sendJson(
        ws,
        createCapabilitiesEvent({
          commandId: cmd.command_id,
          scope: isLocalAdmin(ws) ? "local" : "remote"
        }) as unknown as Record<string, unknown>
      );
      break;
    }

    case "events.replay": {
      handleEventsReplay(ws, cmd, {
        send: sendJson,
        scope: isLocalAdmin(ws) ? "local" : "remote"
      });
      break;
    }

    case "run.create": {
      if (payload.run_id !== undefined &&
          (typeof payload.run_id !== "string" || !payload.run_id.trim())) {
        sendJson(ws, createZoraEvent("error", 0, {
          command_id: cmd.command_id,
          code: "INVALID_INPUT",
          message: "run_id must be a non-empty string"
        }, { source: "system" }));
        return;
      }
      const inputParts: ContentPart[] = Array.isArray(payload.input)
        ? payload.input
        : [{ type: "text", text: String(payload.input ?? "Hello") }];
      if (ws.data?.browser && (payload.skill_selection?.id === SELF_MANAGEMENT ||
          inputParts.some(part => part?.type === "text" && typeof part.text === "string" && managementRequest(part.text)))) {
        sendJson(ws, { schema_version: "zora.event.v1", type: "error", event_id: crypto.randomUUID(),
          seq: 0, created_at: Date.now(), source: "system", scope: "local",
          payload: { command_id: cmd.command_id, code: "FORBIDDEN", message: "请在本机桌面端使用 Zora 自管理" } });
        return;
      }
      const privacyMode = (payload.privacy_mode || "local_only") as PrivacyMode;

      try {
        startCreatedRun(ws, {
          inputParts,
          skillSelection: selectionSchema.optional().parse(payload.skill_selection),
          privacyMode,
          runId: payload.run_id,
          threadId: payload.thread_id,
          modelId: payload.model_id ? String(payload.model_id) : undefined,
          actorId: cmd.actor_id,
          remote: false
        });
      } catch (err: unknown) {
        const message = err instanceof Error ? err.message : String(err);
        logger.error("run", "run.create failed", { error: message });
        const failRunId = payload.run_id || `run_err_${Date.now()}`;
        bindSocket(failRunId, ws);
        allSockets.add(ws);
        ws.send(
          JSON.stringify({
            schema_version: "zora.event.v1",
            event_id: `evt_err_${Date.now()}`,
            type: "run.failed",
            run_id: failRunId,
            seq: 0,
            created_at: Date.now(),
            source: "system",
            scope: "local",
            payload: { status: "failed", error: `run.create failed: ${message}` }
          })
        );
      }
      break;
    }

    case "run.cancel": {
      const runId = payload.run_id as string;
      if (!runId) break;
      bindSocket(runId, ws);
      try {
        const state = runner.cancelRun(runId);
        await eventBus.publish(
          "run.cancelled",
          { status: "cancelled" },
          { runId, threadId: state.threadId, source: "system" }
        );
      } catch (err) {
        console.error("cancel failed:", err);
      }
      break;
    }

    case "run.pause": {
      const runId = String(payload.run_id ?? "");
      if (!runId) break;
      bindSocket(runId, ws);
      try {
        const state = runner.pauseRun(runId);
        await eventBus.publish(
          "run.status_changed",
          { status: "paused" },
          { runId, threadId: state.threadId, source: "system" }
        );
      } catch (err) {
        console.error("pause failed:", err);
      }
      break;
    }

    case "run.resume": {
      const runId = String(payload.run_id ?? "");
      if (!runId) break;
      bindSocket(runId, ws);
      void runner.resumeRun(runId).catch((err) => {
        console.error("resume failed:", err);
      });
      break;
    }

    case "run.model.set": {
      const runId = String(payload.run_id ?? "");
      const modelId = String(payload.model_id ?? "");
      if (!runId || !modelId) break;
      bindSocket(runId, ws);
      try {
        const state = runner.setRunModel(runId, modelId);
        await eventBus.publish(
          "run.model_changed",
          { model_id: modelId },
          { runId, threadId: state.threadId, source: "system" }
        );
      } catch (err) {
        console.error("model selection failed:", err);
      }
      break;
    }

    case "model.list": {
      const models = modelRouter.getBackendMetadataList();
      ws.send(
        JSON.stringify({
          schema_version: "zora.event.v1",
          event_id: `evt_models_${Date.now()}`,
          type: "model.list_response",
          seq: 0,
          created_at: Date.now(),
          source: "system",
          scope: "local",
          payload: { models }
        })
      );
      break;
    }

    case "model.test": {
      try {
        const result = await modelRouter.testEndpoint({
          name: payload.name,
          provider: payload.provider,
          purpose: payload.purpose,
          generateSample: payload.generate_sample === true,
          endpoint: String(payload.endpoint ?? ""),
          apiKey: String(payload.api_key ?? ""),
          modelId: String(payload.model_id ?? ""),
          thinkingControl: payload.thinking_control,
          thinkingOffValue: payload.thinking_off_value,
          existingId: payload.id ? String(payload.id) : undefined
        });
        ws.send(
          JSON.stringify({
            schema_version: "zora.event.v1",
            event_id: `evt_model_test_${Date.now()}`,
            type: result.type,
            seq: 0,
            created_at: Date.now(),
            source: "system",
            scope: "local",
            payload: result.payload
          })
        );
      } catch (err: unknown) {
        const message = err instanceof Error ? err.message : String(err);
        ws.send(
          JSON.stringify({
            schema_version: "zora.event.v1",
            event_id: `evt_model_test_${Date.now()}`,
            type: "model.test_response",
            seq: 0,
            created_at: Date.now(),
            source: "system",
            scope: "local",
            payload: {
              ok: false,
              error: { code: "TEST_ERROR", message }
            }
          })
        );
      }
      break;
    }

    case "model.add": {
      const added = modelRouter.addEndpoint({
        parameters: payload.capability?.parameters,
        name: String(payload.name ?? ""),
        endpoint: String(payload.endpoint ?? ""),
        apiKey: String(payload.api_key ?? ""),
        modelId: String(payload.model_id ?? ""),
        provider: payload.provider,
        purpose: payload.purpose,
        probeId: payload.probe_id,
        capability: payload.capability
          ? {
              provider: payload.capability.provider,
              supportsThinking: payload.capability.supports_thinking,
              supportsDisableThinking: payload.capability.supports_disable_thinking,
              thinkingControl: payload.capability.thinking_control,
              thinkingOffValue: payload.capability.thinking_off_value,
              defaultThinking: payload.capability.default_thinking
            }
          : undefined
      });
      if (!added.ok) {
        ws.send(
          JSON.stringify({
            schema_version: "zora.event.v1",
            event_id: `evt_models_${Date.now()}`,
            type: "model.add_response",
            seq: 0,
            created_at: Date.now(),
            source: "system",
            scope: "local",
            payload: {
              ok: false,
              error: { code: added.code, message: added.message }
            }
          })
        );
        break;
      }
      const models = modelRouter.getBackendMetadataList();
      ws.send(
        JSON.stringify({
          schema_version: "zora.event.v1",
          event_id: `evt_models_${Date.now()}`,
          type: "model.list_response",
          seq: 0,
          created_at: Date.now(),
          source: "system",
          scope: "local",
          payload: { models, added_id: added.id }
        })
      );
      break;
    }

    case "model.update": {
      const id = String(payload.id ?? "");
      if (!id) {
        ws.send(
          JSON.stringify({
            schema_version: "zora.event.v1",
            event_id: `evt_models_${Date.now()}`,
            type: "model.add_response",
            seq: 0,
            created_at: Date.now(),
            source: "system",
            scope: "local",
            payload: {
              ok: false,
              error: { code: "INVALID_INPUT", message: "id required" }
            }
          })
        );
        break;
      }
      const updated = modelRouter.updateEndpoint({
        parameters: payload.capability?.parameters,
        id,
        name: String(payload.name ?? ""),
        endpoint: String(payload.endpoint ?? ""),
        apiKey: String(payload.api_key ?? ""),
        modelId: String(payload.model_id ?? ""),
        provider: payload.provider,
        purpose: payload.purpose,
        probeId: payload.probe_id,
        activate: payload.activate !== false,
        capability: payload.capability
          ? {
              provider: payload.capability.provider,
              supportsThinking: payload.capability.supports_thinking,
              supportsDisableThinking: payload.capability.supports_disable_thinking,
              thinkingControl: payload.capability.thinking_control,
              thinkingOffValue: payload.capability.thinking_off_value,
              defaultThinking: payload.capability.default_thinking
            }
          : undefined
      });
      if (!updated.ok) {
        ws.send(
          JSON.stringify({
            schema_version: "zora.event.v1",
            event_id: `evt_models_${Date.now()}`,
            type: "model.add_response",
            seq: 0,
            created_at: Date.now(),
            source: "system",
            scope: "local",
            payload: {
              ok: false,
              error: { code: updated.code, message: updated.message }
            }
          })
        );
        break;
      }
      const models = modelRouter.getBackendMetadataList();
      ws.send(
        JSON.stringify({
          schema_version: "zora.event.v1",
          event_id: `evt_models_${Date.now()}`,
          type: "model.list_response",
          seq: 0,
          created_at: Date.now(),
          source: "system",
          scope: "local",
          payload: { models, updated_id: updated.id }
        })
      );
      break;
    }

    case "model.activate": {
      modelRouter.activateEndpoint(payload.id);
      const models = modelRouter.getBackendMetadataList();
      ws.send(
        JSON.stringify({
          schema_version: "zora.event.v1",
          event_id: `evt_models_${Date.now()}`,
          type: "model.list_response",
          seq: 0,
          created_at: Date.now(),
          source: "system",
          scope: "local",
          payload: { models }
        })
      );
      break;
    }

    case "model.delete": {
      modelRouter.deleteEndpoint(payload.id);
      const models = modelRouter.getBackendMetadataList();
      ws.send(
        JSON.stringify({
          schema_version: "zora.event.v1",
          event_id: `evt_models_${Date.now()}`,
          type: "model.list_response",
          seq: 0,
          created_at: Date.now(),
          source: "system",
          scope: "local",
          payload: { models }
        })
      );
      break;
    }

    case "artifact.reveal": {
      try {
        const rawPath = String(payload.path ?? "");
        const absPath = resolveArtifactPath(rawPath);
        if (!fs.existsSync(absPath)) break;
        if (process.platform === "darwin") {
          spawn("open", ["-R", absPath], { detached: true, stdio: "ignore" }).unref();
        } else if (process.platform === "win32") {
          spawn("explorer", ["/select,", absPath], { detached: true, stdio: "ignore" }).unref();
        } else {
          spawn("xdg-open", [path.dirname(absPath)], { detached: true, stdio: "ignore" }).unref();
        }
      } catch (err) {
        logger.warn("artifact", "artifact.reveal rejected", {
          error: err instanceof Error ? err.message : String(err)
        });
      }
      break;
    }

    case "approval.resolve": {
      const { approval_id, decision } = payload;
      logger.info("approval", `Resolved approval ${approval_id} -> ${decision}`);
      const state = runStore.findByApprovalId(approval_id);
      if (state?.activeSkillId === SELF_MANAGEMENT && (!isLocalAdmin(ws) || ws.data?.browser)) {
        sendJson(ws, {schema_version:"zora.event.v1",type:"error",event_id:crypto.randomUUID(),
          seq:0,created_at:Date.now(),source:"system",scope:"local",
          payload:{command_id:cmd.command_id,code:"FORBIDDEN",message:"请在本机桌面端审批历史清理"}});
        return;
      }
      if (state) bindSocket(state.id, ws);
      try {
        await runner.resolveApproval(
          approval_id,
          decision === "approved" ? "approved" : "denied"
        );
      } catch (err) {
        logger.error("approval", "approval.resolve failed", {
          approval_id,
          error: err instanceof Error ? err.message : String(err)
        });
      }
      break;
    }

    case "approval.list": {
      const list = approvalRepository.getPendingApprovals();
      ws.send(
        JSON.stringify({
          schema_version: "zora.event.v1",
          event_id: `evt_appr_list_${Date.now()}`,
          type: "approval.list_response",
          seq: 0,
          created_at: Date.now(),
          source: "system",
          scope: "local",
          payload: { approvals: list }
        })
      );
      break;
    }

    default:
      logger.warn("ws", "Unhandled command type", { type });
      break;
  }
}

export { summarizeIncomingCommand };

export function getHealthStatus() {
  return {
    ok: true,
    name: "@zora/agent",
    version: "0.1.0",
    runtime: "bun",
    pid: process.pid,
    port: getListenPort(),
    hostname: getListenHostname(),
    capabilities: RUNTIME_CAPABILITIES
  };
}

export { runner, runStore, eventBus, AgentRunner, EventBus };
