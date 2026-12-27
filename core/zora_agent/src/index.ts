import { commandErrorMessage, currentLocale, normalizeLocale, t, withLocale } from "./i18n/locale";
import { encodeFrame } from "./events/agui";
import { parseManagementCommand, SELF_MANAGEMENT } from "./skills/selfManagementIntent";
import { z } from "zod";
import { expireHistoryApprovals } from "./tools/selfManagement";
import { skillCommand } from "./skills/commands";
import { selectionSchema, type SkillSelection } from "./skills/matcher";
import { spawn } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { resolveArtifactPath } from "./artifacts";
import {
  ContentPartSchema,
  commandAck,
  createZoraEvent,
  DomainIdSchema,
  PrivacyModeSchema,
  runCreationRejection,
  RUNTIME_CAPABILITIES,
  WorkspaceCommandTypeSchema,
  ZoraCommandSchema,
  type ZoraCommand,
  type CommandAckPayload,
  type ZoraEvent,
  type ZoraEventType
} from "./events/protocol";
import {
  createCapabilitiesEvent,
  createReplayErrorEvent,
  handleEventsReplay
} from "./events/replay";
import {
  runRepository,
  approvalRepository,
  toolCallRepository
} from "./database/repository";
import { modelRouter } from "./models/router";
import { skillRegistry } from "./skills/registry";
import { AgentRunner, InvalidRunCommand } from "./agent/runner";
import { EventBus } from "./events/bus";
import { runStore, threadStore } from "./agent/run/store";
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

const allSockets = new Set<any>();

const eventBus = new EventBus();
const runner = new AgentRunner({
  events: eventBus,
  onHistoryRemoved(ids) {
    broadcastJson(createZoraEvent("thread.history_removed", 0, { thread_ids: ids }, { source: "system" }));
  }
});

function deliverEvent(event: ZoraEvent, payload: string): void {
  if (!event.run_id) return;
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

eventBus.subscribe(deliverEvent);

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
          sendJson(ws, createCapabilitiesEvent());
        }
        logger.info("ws", "Flutter UI Client connected", { clients: allSockets.size });
      },
      message(ws, rawMessage) {
        try {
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
            sendJson(ws, createZoraEvent("error", 0, {
              command_id: json?.command_id,
              code: "INVALID_COMMAND",
              message: withLocale(typeof json?.locale === "string" ? normalizeLocale(json.locale) : currentLocale(),
                () => t("host.invalidCommand"))
            }, { source: "system" }));
            return;
          }

          const cmd = result.data;
          const locale = cmd.locale ? normalizeLocale(cmd.locale) : currentLocale();
          withLocale(locale, () => {
            // Plugin traffic has its own authorization and unicast responses.
            if (cmd.type.startsWith("plugin.")) {
              plugins.handle(ws, cmd);
            } else {
              void handleCommand(ws, cmd).catch((err: unknown) => {
                logger.error("ws", "Command failed", {
                  command_id: cmd.command_id,
                  error: err instanceof Error ? err.message : String(err)
                });
                const scope = isLocalAdmin(ws) ? "local" : "remote";
                const message = t("host.failure");
                const mutation = WorkspaceCommandTypeSchema.safeParse(cmd.type).success;
                const failure = cmd.type === "events.replay"
                  ? createReplayErrorEvent({
                      commandId: cmd.command_id, rawPayload: cmd.payload,
                      code: "INTERNAL_ERROR", message, scope
                    })
                  : createZoraEvent("error", 0, {
                      command_id: cmd.command_id, command_type: cmd.type,
                      code: mutation ? "COMMAND_OUTCOME_UNKNOWN" : "INTERNAL_ERROR", message,
                      thread_id: cmd.payload?.thread_id, run_id: cmd.payload?.run_id,
                      approval_id: cmd.payload?.approval_id, tool_call_id: cmd.payload?.tool_call_id
                    }, { source: "system", scope });
                sendJson(ws, failure);
              });
            }
          });
        } catch (err: unknown) {
          const message = err instanceof Error ? err.message : "Unknown error";
          logger.error("ws", "Error processing websocket message", { error: message });
          sendJson(ws, createZoraEvent("error", 0, {
            code: "INVALID_COMMAND", message: t("host.invalidCommand")
          }, { source: "system" }));
        }
      },
      close(ws, code) {
        allSockets.delete(ws);
        plugins.close(ws);
        skillRegistry.discard(ws);
        noteSocketClose(ws);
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
  expireHistoryApprovals();
  runner.recoverInterruptedRuns();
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
    ws.send(encodeFrame(event));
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
    threadId: string;
    modelId?: string;
    actorId?: string;
    remote?: boolean;
  }
): string {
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

  logger.info("run", `run.create id=${state.id}`, {
    privacy: args.privacyMode,
    remote: Boolean(args.remote)
  });

  void runner.startRun(state.id).catch((err) => {
    logger.error("run", `Run ${state.id} failed`, {
      error: err instanceof Error ? err.message : String(err)
    });
  });
  return state.id;
}

const createRunSchema = z.object({
  thread_id: DomainIdSchema,
  run_id: DomainIdSchema.optional(),
  input: z.array(ContentPartSchema).min(1),
  model_id: z.string().min(1).optional(),
  privacy_mode: PrivacyModeSchema.default("local_only"),
  skill_selection: selectionSchema.optional()
});
const messagePageSchema = z.object({
  before_id: DomainIdSchema.optional(),
  limit: z.number().int().positive().max(500).optional()
});

function threadRow(row: ReturnType<typeof threadStore.list>[number]) {
  return {
    id: row.id, title: row.title, created_at: row.createdAt, updated_at: row.updatedAt,
    active_run_id: row.activeRunId, latest_run_id: row.latestRunId, latest_run_seq: row.latestRunSeq,
    latest_event_seq: row.latestEventSeq,
    status: row.status, model_id: row.modelId
  };
}

async function handleCommand(ws: any, cmd: ZoraCommand): Promise<void> {
  const { type } = cmd;
  const payload = cmd.payload ?? {};
  const scope = isLocalAdmin(ws) ? "local" : "remote";
  function response(event: ZoraEventType, body: Record<string, unknown>) {
    return createZoraEvent(event, 0, { command_id: cmd.command_id, ...body }, { source: "system", scope });
  }
  type Target = Omit<CommandAckPayload, "command_id" | "command_type">;
  function acknowledge(target: Target) {
    sendJson(ws, commandAck({
      command_id: cmd.command_id, command_type: WorkspaceCommandTypeSchema.parse(type), ...target
    }, scope));
  }
  let owner: string | undefined;
  function reject(message: string, code = "INVALID_INPUT") {
    const envelope = type === "device.command" ? payload.envelope ?? payload : undefined;
    const runId = DomainIdSchema.safeParse(envelope?.runId ?? payload.run_id).data;
    const threadId = owner ?? DomainIdSchema.safeParse(envelope?.threadId ?? payload.thread_id).data;
    sendJson(ws, createZoraEvent("error", 0, {
      command_id: cmd.command_id, command_type: type, code, message,
      run_id: runId, thread_id: threadId,
      approval_id: DomainIdSchema.safeParse(payload.approval_id).data,
      tool_call_id: DomainIdSchema.safeParse(payload.tool_call_id).data
    }, { source: "system", scope, runId, threadId }));
  }

  // Resume and approval can continue through the entire agent loop. Their
  // first committed transition decides the receipt, even if later work fails.
  async function runCommand(target: Target, execute: (committed: () => void) => Promise<unknown>) {
    let accepted = false;
    try {
      await execute(() => {
        accepted = true;
        acknowledge(target);
      });
      if (!accepted) reject(t("host.outcome"), "COMMAND_OUTCOME_UNKNOWN");
    } catch (err) {
      if (accepted) {
        logger.error("run", "Execution failed after command acceptance", { command_id: cmd.command_id });
      } else if (err instanceof InvalidRunCommand) {
        reject(err.message, "INVALID_RUN_STATE");
      } else {
        reject(t("host.outcome"), "COMMAND_OUTCOME_UNKNOWN");
      }
    }
  }

  const auth = authorizeWsCommand(ws, type);
  if (!auth.ok) {
    if (type === "events.replay") {
      sendJson(
        ws,
        createReplayErrorEvent({
          commandId: cmd.command_id,
          rawPayload: payload,
          code: "FORBIDDEN",
          message: commandErrorMessage(auth.error),
          scope: "remote"
        })
      );
      return;
    }
    return reject(commandErrorMessage(auth.error), "FORBIDDEN");
  }

  if (
    handleDeviceCommand(ws, cmd, {
      send: sendJson,
      broadcast: broadcastJson,
      createRemoteRun: ({
        actorId,
        input,
        privacyMode,
        runId,
        threadId,
        modelId,
        ws: client
      }) => {
        startCreatedRun(client, {
          inputParts: input,
          privacyMode,
          runId,
          threadId,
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
    handleSecurityCommand(ws, cmd, {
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
        payload:{command_id:cmd.command_id,code:"FORBIDDEN",message:t("host.desktopSkills")}});
      return;
    }
    sendJson(ws, skillCommand(ws,type,payload,cmd.command_id, () => broadcastJson({
      schema_version: "zora.event.v1", event_id: crypto.randomUUID(), type: "skill.changed",
      seq: 0, created_at: Date.now(), source: "system", scope: "local", payload: {}
    })));
    return;
  }

  switch (type) {
    case "thread.create": {
      const id = payload.thread_id === undefined ? crypto.randomUUID() : payload.thread_id;
      const title = payload.title ?? t("host.newChat");
      if (!DomainIdSchema.safeParse(id).success || typeof title !== "string" || !title.trim()) {
        return reject(t("host.threadTitle"));
      }
      if (threadStore.get(id)) return reject(t("host.threadExists"), "THREAD_ALREADY_EXISTS");
      let row;
      try {
        row = threadStore.create(id, title.trim());
      } catch (err) {
        if (err instanceof Error && err.message === "THREAD_DELETED") return reject(commandErrorMessage(err.message), err.message);
        throw err;
      }
      broadcastJson(response("thread.created", { thread_id: id, title: row.title, thread: threadRow(row) }));
      acknowledge({ thread_id: id });
      break;
    }
    case "thread.list":
      sendJson(ws, response("thread.list_response", { threads: threadStore.list().map(threadRow) }));
      break;
    case "thread.delete":
    case "thread.rename":
    case "thread.messages":
    case "run.list": {
      const id = payload.thread_id;
      if (!DomainIdSchema.safeParse(id).success) return reject(t("host.threadId"));
      if (!threadStore.get(id)) return reject(t("host.threadMissing"), "THREAD_NOT_FOUND");
      if (type === "thread.delete") {
        if (!runner.deleteThread(id)) return reject(t("host.threadMissing"), "THREAD_NOT_FOUND");
        broadcastJson(response("thread.deleted", { thread_id: id }));
        acknowledge({ thread_id: id });
      } else if (type === "thread.rename") {
        const title = payload.title;
        if (typeof title !== "string" || !title.trim()) return reject(t("host.titleRequired"));
        const row = threadStore.rename(id, title.trim())!;
        broadcastJson(response("thread.renamed", { thread_id: id, title: row.title, thread: threadRow(row) }));
        acknowledge({ thread_id: id });
      } else if (type === "thread.messages") {
        const page = messagePageSchema.safeParse(payload);
        if (!page.success) return reject(t("host.cursorLimit"));
        const { before_id, limit } = page.data;
        let pageResult;
        try {
          pageResult = threadStore.messages(id, before_id, limit);
        } catch (err) {
          if (err instanceof Error && err.message === "INVALID_MESSAGE_CURSOR") return reject(t("host.cursor"));
          throw err;
        }
        const { messages, hasMore, nextBeforeId } = pageResult;
        sendJson(ws, response("thread.messages_response", {
          thread_id: id, has_more: hasMore, next_before_id: nextBeforeId,
          messages: messages.map(row => ({
            id: row.id, thread_id: row.threadId, run_id: row.runId, run_seq: row.runSeq, role: row.role,
            content_json: JSON.parse(row.contentJson), created_at: row.createdAt,
            last_seq: row.lastSeq, frame_count: row.frameCount, updated_at: row.updatedAt,
            terminal: row.terminal ? JSON.parse(row.terminal) : undefined
          }))
        }));
      } else {
        const runs = runRepository.getRuns(id).map(row => ({
          id: row.id, thread_id: row.threadId, run_seq: row.runSeq, status: row.status, model_id: row.modelId,
          started_at: row.startedAt, completed_at: row.completedAt
        }));
        sendJson(ws, response("run.list_response", { thread_id: id, runs }));
      }
      break;
    }

    case "system.capabilities": {
      sendJson(ws, createCapabilitiesEvent({ commandId: cmd.command_id, scope }));
      break;
    }

    case "events.replay": {
      handleEventsReplay(ws, cmd, { send: sendJson, scope });
      break;
    }

    case "run.create": {
      const parsed = createRunSchema.safeParse(payload);
      if (!parsed.success) return reject(t("host.fieldInvalid", parsed.error.issues[0]!.path.join(".")));
      const request = parsed.data;
      if (ws.data?.browser && (request.skill_selection?.mode === "explicit" && request.skill_selection.id === SELF_MANAGEMENT ||
          request.input.some(part => part.type === "text" && parseManagementCommand(part.text)))) {
        return reject(t("host.desktopManagement"), "FORBIDDEN");
      }
      try {
        const runId = startCreatedRun(ws, {
          inputParts: request.input,
          skillSelection: request.skill_selection,
          privacyMode: request.privacy_mode,
          runId: request.run_id,
          threadId: request.thread_id,
          modelId: request.model_id,
          actorId: cmd.actor_id
        });
        acknowledge({ run_id: runId, thread_id: request.thread_id });
      } catch (err) {
        const code = runCreationRejection(err);
        if (code) return reject(commandErrorMessage(code), code);
        throw err;
      }
      break;
    }

    case "run.cancel":
    case "run.pause":
    case "run.resume":
    case "run.model.set": {
      const runId = payload.run_id;
      if (!DomainIdSchema.safeParse(runId).success) return reject(t("host.runId"));
      const run = runRepository.getRun(runId);
      if (!run) return reject(t("host.runMissing"), "RUN_NOT_FOUND");
      owner = run.threadId;
      if (run.completedAt !== null) return reject(t("host.runEnded"), "INVALID_RUN_STATE");
      const modelId = payload.model_id;
      if (type === "run.model.set" && (typeof modelId !== "string" || !modelId.trim())) {
        return reject(t("host.modelId"));
      }
      return runCommand({ run_id: runId, thread_id: owner }, async committed => {
        if (type === "run.cancel") {
          await runner.cancelRun(runId);
        } else if (type === "run.resume") {
          await runner.resumeRun(runId, committed);
          return;
        } else if (type === "run.pause") {
          await runner.pauseRun(runId);
        } else {
          const state = runner.setRunModel(runId, modelId);
          await eventBus.publish("run.model_changed", { model_id: modelId },
            { runId, threadId: state.threadId, source: "system" });
        }
        committed();
      });
    }

    case "model.list": {
      const models = modelRouter.getBackendMetadataList();
      ws.send(
        encodeFrame({
          schema_version: "zora.event.v1",
          event_id: crypto.randomUUID(),
          type: "model.list_response",
          seq: 0,
          created_at: Date.now(),
          source: "system",
          scope: "local",
          payload: { command_id: cmd.command_id, models }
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
          encodeFrame({
            schema_version: "zora.event.v1",
            event_id: crypto.randomUUID(),
            type: result.type,
            seq: 0,
            created_at: Date.now(),
            source: "system",
            scope: "local",
            payload: { ...result.payload, command_id: cmd.command_id }
          })
        );
      } catch (err: unknown) {
        const message = err instanceof Error ? err.message : String(err);
        ws.send(
          encodeFrame({
            schema_version: "zora.event.v1",
            event_id: crypto.randomUUID(),
            type: "model.test_response",
            seq: 0,
            created_at: Date.now(),
            source: "system",
            scope: "local",
            payload: {
              command_id: cmd.command_id,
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
          encodeFrame({
            schema_version: "zora.event.v1",
            event_id: crypto.randomUUID(),
            type: "model.add_response",
            seq: 0,
            created_at: Date.now(),
            source: "system",
            scope: "local",
            payload: {
              command_id: cmd.command_id,
              ok: false,
              error: { code: added.code, message: added.message }
            }
          })
        );
        break;
      }
      const models = modelRouter.getBackendMetadataList();
      ws.send(
        encodeFrame({
          schema_version: "zora.event.v1",
          event_id: crypto.randomUUID(),
          type: "model.list_response",
          seq: 0,
          created_at: Date.now(),
          source: "system",
          scope: "local",
          payload: { command_id: cmd.command_id, models, added_id: added.id }
        })
      );
      break;
    }

    case "model.update": {
      const id = String(payload.id ?? "");
      if (!id) {
        ws.send(
          encodeFrame({
            schema_version: "zora.event.v1",
            event_id: crypto.randomUUID(),
            type: "model.add_response",
            seq: 0,
            created_at: Date.now(),
            source: "system",
            scope: "local",
            payload: {
              command_id: cmd.command_id,
              ok: false,
              error: { code: "INVALID_INPUT", message: t("host.idRequired") }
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
          encodeFrame({
            schema_version: "zora.event.v1",
            event_id: crypto.randomUUID(),
            type: "model.add_response",
            seq: 0,
            created_at: Date.now(),
            source: "system",
            scope: "local",
            payload: {
              command_id: cmd.command_id,
              ok: false,
              error: { code: updated.code, message: updated.message }
            }
          })
        );
        break;
      }
      const models = modelRouter.getBackendMetadataList();
      ws.send(
        encodeFrame({
          schema_version: "zora.event.v1",
          event_id: crypto.randomUUID(),
          type: "model.list_response",
          seq: 0,
          created_at: Date.now(),
          source: "system",
          scope: "local",
          payload: { command_id: cmd.command_id, models, updated_id: updated.id }
        })
      );
      break;
    }

    case "model.activate": {
      modelRouter.activateEndpoint(payload.id);
      const models = modelRouter.getBackendMetadataList();
      ws.send(
        encodeFrame({
          schema_version: "zora.event.v1",
          event_id: crypto.randomUUID(),
          type: "model.list_response",
          seq: 0,
          created_at: Date.now(),
          source: "system",
          scope: "local",
          payload: { command_id: cmd.command_id, models }
        })
      );
      break;
    }

    case "model.delete": {
      modelRouter.deleteEndpoint(payload.id);
      const models = modelRouter.getBackendMetadataList();
      ws.send(
        encodeFrame({
          schema_version: "zora.event.v1",
          event_id: crypto.randomUUID(),
          type: "model.list_response",
          seq: 0,
          created_at: Date.now(),
          source: "system",
          scope: "local",
          payload: { command_id: cmd.command_id, models }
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
      const { run_id, tool_call_id, approval_id, decision } = payload;
      if (!DomainIdSchema.safeParse(run_id).success || !DomainIdSchema.safeParse(tool_call_id).success ||
          !DomainIdSchema.safeParse(approval_id).success ||
          (decision !== "approved" && decision !== "denied")) return reject(t("host.approvalInvalid"));
      owner = runRepository.getRun(run_id)?.threadId;
      const pending = toolCallRepository.getPendingApprovalForRun(run_id);
      if (!owner || !pending || pending.approvalId !== approval_id || pending.toolCall.id !== tool_call_id) {
        return reject(t("host.approvalMissing"), "APPROVAL_NOT_FOUND");
      }
      if (pending.toolCall.skillId === SELF_MANAGEMENT && (!isLocalAdmin(ws) || ws.data?.browser)) {
        return reject(t("host.desktopApproval"), "FORBIDDEN");
      }
      return runCommand({ run_id, thread_id: owner, approval_id, tool_call_id },
        committed => runner.resolveApproval(approval_id, decision, committed));
    }

    case "approval.list": {
      const approvals = approvalRepository.getPendingApprovals().map(row => ({
        id: row.id, thread_id: row.threadId, run_id: row.runId, tool_call_id: row.toolCallId,
        summary: row.summary, details: row.details, status: row.status, created_at: row.createdAt
      }));
      sendJson(ws, response("approval.list_response", { approvals }));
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
