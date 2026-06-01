import { ZoraCommandSchema, createZoraEvent, type ZoraEvent } from "./events/protocol";
import { runRepository, messageRepository, eventRepository, auditRepository } from "./database/repository";
import { modelRouter } from "./models/router";

const port = process.env.PORT || 8080;

interface ActiveRun {
  runId: string;
  threadId: string;
  seq: number;
  input: string;
  ws: any; // WebSocket instance
  status: "running" | "paused_for_approval";
  privacyMode: string;
  toolCallId?: string;
  approvalId?: string;
}

const activeRuns = new Map<string, ActiveRun>();

if (import.meta.main) {
  console.log(`Starting Zora Agent local server on port ${port}...`);

  Bun.serve({
    port: port,
    fetch(req, server) {
      if (server.upgrade(req)) {
        return;
      }
      return new Response("Zora Agent WebSocket Server. Please connect via WebSocket.", { status: 200 });
    },
    websocket: {
      open(ws) {
        console.log("Flutter UI Client connected.");
      },
      message(ws, rawMessage) {
        try {
          const text = typeof rawMessage === "string" ? rawMessage : new TextDecoder().decode(rawMessage);
          const json = JSON.parse(text);
          
          console.log("Received raw command:", json);
          const result = ZoraCommandSchema.safeParse(json);
          if (!result.success) {
            console.error("Invalid command payload:", result.error);
            ws.send(JSON.stringify({
              type: "error",
              payload: {
                code: "INVALID_COMMAND",
                message: result.error.message
              }
            }));
            return;
          }

          const cmd = result.data;
          handleCommand(ws, cmd);

        } catch (err: any) {
          console.error("Error processing websocket message:", err);
          ws.send(JSON.stringify({
            type: "error",
            payload: {
              code: "INTERNAL_ERROR",
              message: err.message || "Unknown error"
            }
          }));
        }
      },
      close(ws, code, message) {
        console.log("Flutter UI Client disconnected. Code:", code);
      }
    }
  });
}

function handleCommand(ws: any, cmd: any) {
  const { type, payload } = cmd;

  switch (type) {
    case "run.list": {
      const list = runRepository.getRuns();
      console.log(`Retrieved ${list.length} runs from SQLite`);
      ws.send(JSON.stringify({
        schema_version: "zora.event.v1",
        event_id: `evt_list_${Date.now()}`,
        type: "run.list_response",
        seq: 0,
        created_at: Date.now(),
        source: "system",
        scope: "local",
        payload: { runs: list }
      }));
      break;
    }

    case "events.replay": {
      const { run_id, from_seq } = payload;
      console.log(`Replaying events for run: ${run_id} from seq: ${from_seq || 0}`);
      const events = eventRepository.getEventsForRun(run_id, from_seq || 0);
      for (const evt of events) {
        ws.send(JSON.stringify(evt));
      }
      break;
    }

    case "run.create": {
      const runId = `run_${Math.random().toString(36).substring(2, 9)}`;
      const threadId = `thread_${Math.random().toString(36).substring(2, 9)}`;
      const inputText = payload.input?.[0]?.text || "Hello";
      const title = `清理任务: "${inputText}"`;
      const privacyMode = payload.privacy_mode || "local_only";
      
      // Store in SQLite database before running
      runRepository.createRun(runId, "device_local", title, payload.input);
      auditRepository.addAuditEvent(runId, "user_local", "run.create", payload);

      const newRun: ActiveRun = {
        runId,
        threadId,
        seq: 1,
        input: inputText,
        ws,
        status: "running",
        privacyMode
      };
      
      activeRuns.set(runId, newRun);
      
      // Start async execution flow
      executeRunFlow(newRun);
      break;
    }

    case "model.list": {
      const models = modelRouter.getBackendMetadataList();
      ws.send(JSON.stringify({
        schema_version: "zora.event.v1",
        event_id: `evt_models_${Date.now()}`,
        type: "model.list_response",
        seq: 0,
        created_at: Date.now(),
        source: "system",
        scope: "local",
        payload: { models }
      }));
      break;
    }

    case "model.add": {
      const { name, endpoint, api_key, model_id } = payload;
      const newId = modelRouter.addEndpoint(name, endpoint, api_key, model_id);
      console.log(`Added new model endpoint: ${name} (${newId})`);
      const models = modelRouter.getBackendMetadataList();
      ws.send(JSON.stringify({
        schema_version: "zora.event.v1",
        event_id: `evt_models_${Date.now()}`,
        type: "model.list_response",
        seq: 0,
        created_at: Date.now(),
        source: "system",
        scope: "local",
        payload: { models }
      }));
      break;
    }

    case "model.activate": {
      const { id } = payload;
      modelRouter.activateEndpoint(id);
      console.log(`Activated model endpoint: ${id}`);
      const models = modelRouter.getBackendMetadataList();
      ws.send(JSON.stringify({
        schema_version: "zora.event.v1",
        event_id: `evt_models_${Date.now()}`,
        type: "model.list_response",
        seq: 0,
        created_at: Date.now(),
        source: "system",
        scope: "local",
        payload: { models }
      }));
      break;
    }

    case "model.delete": {
      const { id } = payload;
      modelRouter.deleteEndpoint(id);
      console.log(`Deleted model endpoint: ${id}`);
      const models = modelRouter.getBackendMetadataList();
      ws.send(JSON.stringify({
        schema_version: "zora.event.v1",
        event_id: `evt_models_${Date.now()}`,
        type: "model.list_response",
        seq: 0,
        created_at: Date.now(),
        source: "system",
        scope: "local",
        payload: { models }
      }));
      break;
    }
    
    case "approval.resolve": {
      const { approval_id, decision } = payload;
      console.log(`Received approval resolution: ${approval_id} -> ${decision}`);
      
      // Find the run waiting for this approval
      let targetRun: ActiveRun | undefined;
      for (const run of activeRuns.values()) {
        if (run.approvalId === approval_id) {
          targetRun = run;
          break;
        }
      }
      
      if (!targetRun) {
        console.error(`No active run found for approval_id: ${approval_id}`);
        return;
      }
      
      if (decision === "approved") {
        resumeRunFlow(targetRun, true);
      } else {
        resumeRunFlow(targetRun, false);
      }
      break;
    }
    
    default:
      console.warn("Unhandled command type:", type);
      break;
  }
}

async function sendEvent(run: ActiveRun, type: string, payload: any, source: "agent" | "system" | "tool" | "model" = "agent") {
  const event = createZoraEvent(type, run.seq++, payload, {
    runId: run.runId,
    threadId: run.threadId,
    source
  });
  console.log(`Sending event [${event.seq}]: ${event.type}`);
  
  // Persist to SQLite event_log
  eventRepository.addEvent(event);

  // Write security auditing events
  if (type.startsWith("tool.") || type.startsWith("approval.") || type.startsWith("policy.")) {
    auditRepository.addAuditEvent(run.runId, "user_local", type, payload);
  }

  run.ws.send(JSON.stringify(event));
  await new Promise(r => setTimeout(r, 200)); // subtle artificial delay for UX pacing
}

async function executeRunFlow(run: ActiveRun) {
  // 1. Started
  await sendEvent(run, "run.started", { status: "running" }, "system");

  // 2. Obtain current active backend
  const backend = modelRouter.getActiveBackend();
  console.log(`Routing execution to model backend: ${backend.name} (${backend.id})`);

  // 3. Privacy Boundary Check
  const isAllowed = modelRouter.validatePrivacyPolicy(backend, run.privacyMode);
  if (!isAllowed) {
    console.error(`Privacy Violation! Cloud model ${backend.name} is blocked in privacy mode: ${run.privacyMode}`);
    
    // Log audit event
    auditRepository.addAuditEvent(run.runId, "system", "policy.violation", {
      backend_id: backend.id,
      backend_name: backend.name,
      privacy_mode: run.privacyMode
    });

    // Mark run as failed
    runRepository.updateRunStatus(run.runId, "failed");
    
    // Send event failure to client
    await sendEvent(run, "run.failed", {
      status: "failed",
      error: `Security Policy Violation: Cloud model "${backend.name}" is blocked under LocalOnly mode.`
    }, "system");

    activeRuns.delete(run.runId);
    return;
  }

  // 4. Invoke LLM generation stream
  await sendEvent(run, "message.started", { message_id: `msg_${run.runId}_1`, role: "assistant" });

  const modelReq = {
    model: backend.id,
    messages: [
      { role: "user" as const, content: run.input }
    ]
  };

  let fullResponse = "";
  let streamError = "";

  try {
    for await (const chunk of backend.generateStream(modelReq)) {
      if (chunk.error) {
        streamError = chunk.error;
        break;
      }
      if (chunk.text) {
        fullResponse += chunk.text;
        await sendEvent(run, "message.delta", {
          message_id: `msg_${run.runId}_1`,
          role: "assistant",
          delta: chunk.text
        });
      }
    }
  } catch (err: any) {
    streamError = err.message || "Stream runtime exception";
  }

  if (streamError) {
    console.error(`Error during LLM stream generation: ${streamError}`);
    runRepository.updateRunStatus(run.runId, "failed");
    await sendEvent(run, "run.failed", { status: "failed", error: `LLM inference failed: ${streamError}` }, "system");
    activeRuns.delete(run.runId);
    return;
  }

  // 5. Message Completed
  await sendEvent(run, "message.completed", { message_id: `msg_${run.runId}_1` });
  
  // Save assistant message to SQLite
  messageRepository.addMessage(`msg_${run.runId}_1`, run.runId, "assistant", { text: fullResponse });

  // 6. Tool Request (simulated cleanup shell execution)
  const toolCallId = `tool_${Math.random().toString(36).substring(2, 9)}`;
  run.toolCallId = toolCallId;
  await sendEvent(run, "tool.requested", {
    tool_call_id: toolCallId,
    tool_name: "shell.run",
    risk: "high",
    requires_approval: true,
    preview: {
      command: "rm -rf /Users/a1111/Downloads/temp_cache/*"
    }
  }, "system");
  
  // 7. Approval Request
  const approvalId = `appr_${Math.random().toString(36).substring(2, 9)}`;
  run.approvalId = approvalId;
  run.status = "paused_for_approval";
  
  // Update status in SQLite
  runRepository.updateRunStatus(run.runId, "waiting_for_approval");

  await sendEvent(run, "run.status_changed", { status: "waiting_for_approval" }, "system");
  await sendEvent(run, "approval.requested", {
    approval_id: approvalId,
    tool_call_id: toolCallId,
    risk: "high",
    summary: "Agent 计划执行清理临时文件的 Shell 命令",
    details: {
      command: "rm -rf /Users/a1111/Downloads/temp_cache/*"
    }
  }, "system");
}

async function resumeRunFlow(run: ActiveRun, approved: boolean) {
  run.status = "running";
  
  // Update status in SQLite
  runRepository.updateRunStatus(run.runId, "running");

  // Send approval result
  await sendEvent(run, "approval.resolved", {
    approval_id: run.approvalId,
    decision: approved ? "approved" : "denied"
  }, "system");
  
  await sendEvent(run, "run.status_changed", { status: "running" }, "system");
  
  if (approved) {
    // Tool Started
    await sendEvent(run, "tool.started", { tool_call_id: run.toolCallId }, "tool");
    await new Promise(r => setTimeout(r, 800)); // Simulate shell running
    
    // Tool Completed
    await sendEvent(run, "tool.completed", {
      tool_call_id: run.toolCallId,
      result: "Cleared 12 items (340 MB) successfully."
    }, "tool");
    
    // Final assistant reply
    await sendEvent(run, "message.started", { message_id: `msg_${run.runId}_2`, role: "assistant" });
    const successReply = "清理完成！共释放了 340 MB 空间。";
    const chunks = successReply.split(/(?=！| )/);
    for (const chunk of chunks) {
      await sendEvent(run, "message.delta", {
        message_id: `msg_${run.runId}_2`,
        role: "assistant",
        delta: chunk
      });
      await new Promise(r => setTimeout(r, 100));
    }
    await sendEvent(run, "message.completed", { message_id: `msg_${run.runId}_2` });
    
    // Save final message to SQLite
    messageRepository.addMessage(`msg_${run.runId}_2`, run.runId, "assistant", { text: successReply });

    // Run completed
    runRepository.updateRunStatus(run.runId, "completed");
    await sendEvent(run, "run.completed", { status: "completed" }, "system");
  } else {
    // Tool Denied
    await sendEvent(run, "tool.denied", {
      tool_call_id: run.toolCallId,
      reason: "User denied execution permission."
    }, "system");
    
    // Final assistant reply
    await sendEvent(run, "message.started", { message_id: `msg_${run.runId}_2`, role: "assistant" });
    const cancelReply = "命令已被拒绝。我已停止该操作。";
    for (const chunk of cancelReply.split(/(?=。| )/)) {
      await sendEvent(run, "message.delta", {
        message_id: `msg_${run.runId}_2`,
        role: "assistant",
        delta: chunk
      });
      await new Promise(r => setTimeout(r, 100));
    }
    await sendEvent(run, "message.completed", { message_id: `msg_${run.runId}_2` });
    
    // Save final message to SQLite
    messageRepository.addMessage(`msg_${run.runId}_2`, run.runId, "assistant", { text: cancelReply });

    // Run failed/cancelled
    runRepository.updateRunStatus(run.runId, "failed");
    await sendEvent(run, "run.failed", { status: "failed", error: "User denied execution." }, "system");
  }
  
  activeRuns.delete(run.runId);
}

export function getHealthStatus() {
  return {
    ok: true,
    name: "@zora/agent",
    version: "0.1.0",
    runtime: "bun"
  };
}
