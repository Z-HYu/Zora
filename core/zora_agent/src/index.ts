import { ZoraCommandSchema, createZoraEvent, type ZoraEvent } from "./events/protocol";
import { runRepository, messageRepository, eventRepository, auditRepository, toolCallRepository, approvalRepository, skillRepository } from "./database/repository";
import { modelRouter } from "./models/router";
import { toolRegistry } from "./tools/registry";
import { policyEngine } from "./policies/engine";
import { skillRegistry } from "./skills/registry";
import { skillMatcher } from "./skills/matcher";
import db from "./database/db";
import { toolCalls, approvals, eventLog, messages } from "./database/schema";
import { eq, desc, asc } from "drizzle-orm";

const port = process.env['PORT'] || 8080;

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
  activatedSkillId?: string;
  skillActivationId?: string;
}

const activeRuns = new Map<string, ActiveRun>();

if (import.meta.main) {
  console.log(`Starting Zora Agent local server on port ${port}...`);

  // Scan local skills directory on startup
  (async () => {
    try {
      await skillRegistry.scan();
    } catch (e) {
      console.error("Error scanning skills:", e);
    }
  })();

  Bun.serve({
    port: Number(port),
    hostname: "0.0.0.0",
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
        ws.send(JSON.stringify({
          ...evt,
          is_replay: true
        }));
      }
      break;
    }

    case "run.create": {
      const inputText = payload.input?.[0]?.text || "Hello";
      const privacyMode = payload.privacy_mode || "local_only";
      
      let runId = payload.run_id;
      let threadId = payload.thread_id;
      
      if (!runId) {
        runId = `run_${Math.random().toString(36).substring(2, 9)}`;
        threadId = `thread_${Math.random().toString(36).substring(2, 9)}`;
        
        let title = inputText.trim();
        if (title.length > 30) {
          title = title.substring(0, 28) + "...";
        }
        runRepository.createRun(runId, "device_local", title, payload.input);
        
        // Save first user prompt to messages table
        messageRepository.addMessage(`msg_user_${Date.now()}`, runId, "user", { text: inputText });
      } else {
        if (!threadId) {
          threadId = `thread_${Math.random().toString(36).substring(2, 9)}`;
        }
        // For existing runs, set status back to running in DB
        runRepository.updateRunStatus(runId, "running");
        // Save user prompt to messages table
        const userMsgId = `msg_user_${Date.now()}`;
        messageRepository.addMessage(userMsgId, runId, "user", { text: inputText });
      }
      
      auditRepository.addAuditEvent(runId, "user_local", "run.create", payload);

      const nextSeq = getNextSeqForRun(runId);

      const newRun: ActiveRun = {
        runId,
        threadId,
        seq: nextSeq,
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

    case "approval.list": {
      const list = approvalRepository.getPendingApprovals();
      console.log(`Retrieved ${list.length} pending approvals from SQLite`);
      ws.send(JSON.stringify({
        schema_version: "zora.event.v1",
        event_id: `evt_appr_list_${Date.now()}`,
        type: "approval.list_response",
        seq: 0,
        created_at: Date.now(),
        source: "system",
        scope: "local",
        payload: { approvals: list }
      }));
      break;
    }

    case "skill.list": {
      const list = skillRegistry.getSkills().map(s => ({
        id: s.metadata.id,
        name: s.metadata.name,
        version: s.metadata.version,
        description: s.metadata.description,
        triggers: s.metadata.triggers,
        capabilities: s.metadata.capabilities,
        permissions: s.metadata.permissions,
        tools: s.metadata.tools,
        platforms: s.metadata.platforms,
        enabled: s.enabled,
        instructions: s.instructions
      }));
      ws.send(JSON.stringify({
        schema_version: "zora.event.v1",
        event_id: `evt_skills_${Date.now()}`,
        type: "skill.list_response",
        seq: 0,
        created_at: Date.now(),
        source: "system",
        scope: "local",
        payload: { skills: list }
      }));
      break;
    }

    case "skill.toggle": {
      const { id, enabled } = payload;
      skillRegistry.toggleSkill(id, enabled);
      console.log(`Toggled skill: ${id} -> ${enabled}`);
      const list = skillRegistry.getSkills().map(s => ({
        id: s.metadata.id,
        name: s.metadata.name,
        version: s.metadata.version,
        description: s.metadata.description,
        triggers: s.metadata.triggers,
        capabilities: s.metadata.capabilities,
        permissions: s.metadata.permissions,
        tools: s.metadata.tools,
        platforms: s.metadata.platforms,
        enabled: s.enabled,
        instructions: s.instructions
      }));
      ws.send(JSON.stringify({
        schema_version: "zora.event.v1",
        event_id: `evt_skills_${Date.now()}`,
        type: "skill.list_response",
        seq: 0,
        created_at: Date.now(),
        source: "system",
        scope: "local",
        payload: { skills: list }
      }));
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

function getNextSeqForRun(runId: string): number {
  const rows = db.select({ seq: eventLog.seq })
    .from(eventLog)
    .where(eq(eventLog.runId, runId))
    .orderBy(desc(eventLog.seq))
    .limit(1)
    .all();
  if (rows.length === 0) {
    return 1;
  }
  return rows[0].seq + 1;
}

async function executeRunFlow(run: ActiveRun) {
  // 1. Started
  await sendEvent(run, "run.started", { status: "running" }, "system");

  // Send user prompt events so they are visible in timeline & event_log history
  const userMsgId = `msg_user_init_${Date.now()}`;
  await sendEvent(run, "message.started", { message_id: userMsgId, role: "user" }, "agent");
  await sendEvent(run, "message.delta", { message_id: userMsgId, role: "user", delta: run.input }, "agent");
  await sendEvent(run, "message.completed", { message_id: userMsgId }, "agent");

  // Match local skill
  try {
    const skillMatch = skillMatcher.match(run.input);
    if (skillMatch) {
      const loadedSkill = skillRegistry.getSkill(skillMatch.skillId);
      if (loadedSkill) {
        const skillActivationId = `sk_act_${Math.random().toString(36).substring(2, 9)}`;
        run.activatedSkillId = skillMatch.skillId;
        run.skillActivationId = skillActivationId;

        // Persist skill activation record
        skillRepository.addSkillActivation(
          skillActivationId,
          skillMatch.skillId,
          run.runId,
          Math.round(skillMatch.score * 100),
          skillMatch.reason
        );

        // Emit skill.activated event to client
        await sendEvent(run, "skill.activated", {
          skill_id: skillMatch.skillId,
          skill_name: loadedSkill.metadata.name,
          version: loadedSkill.metadata.version,
          match_score: Math.round(skillMatch.score * 100),
          reason: skillMatch.reason
        }, "system");
      }
    }
  } catch (err) {
    console.error("Error matching or activating skill:", err);
  }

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
    if (run.skillActivationId) {
      skillRepository.completeSkillActivation(run.skillActivationId, "failed");
    }
    
    // Send event failure to client
    await sendEvent(run, "run.failed", {
      status: "failed",
      error: `Security Policy Violation: Cloud model "${backend.name}" is blocked under LocalOnly mode.`
    }, "system");

    activeRuns.delete(run.runId);
    return;
  }

  // Fetch historical messages for this run to build multi-turn context (limit to last 3 rounds / 6 messages)
  const historyRows = db.select()
    .from(messages)
    .where(eq(messages.runId, run.runId))
    .orderBy(asc(messages.createdAt))
    .all();

  const recentHistoryRows = historyRows.slice(-6);

  const modelMessages = recentHistoryRows.map(r => {
    const contentObj = JSON.parse(r.contentJson);
    return {
      role: r.role as "user" | "assistant",
      content: contentObj.text || ""
    };
  });

  // Ensure LLM context starts with a user message (remove leading assistant messages if sliced history started with assistant)
  while (modelMessages.length > 0 && modelMessages[0].role === "assistant") {
    modelMessages.shift();
  }

  if (modelMessages.length === 0) {
    modelMessages.push({ role: "user", content: run.input });
  }

  // Prepend Matched Skill Instruction (SOP) into context
  if (run.activatedSkillId) {
    const loadedSkill = skillRegistry.getSkill(run.activatedSkillId);
    if (loadedSkill && loadedSkill.instructions) {
      modelMessages.unshift({
        role: "system" as any,
        content: `Skill instructions for "${loadedSkill.metadata.name}":\n\n${loadedSkill.instructions}\n\nStrictly follow the safety and workflow rules specified above.`
      });
    }
  }

  const assistantMsgId = `msg_${run.runId}_${Date.now()}_${Math.random().toString(36).substring(2, 6)}`;
  await sendEvent(run, "message.started", { message_id: assistantMsgId, role: "assistant" });

  const modelReq = {
    model: backend.id,
    messages: modelMessages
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
          message_id: assistantMsgId,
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
  await sendEvent(run, "message.completed", { message_id: assistantMsgId });
  
  // Save assistant message to SQLite
  messageRepository.addMessage(assistantMsgId, run.runId, "assistant", { text: fullResponse });

  // 6. Tool Request parsing from prompt
  let toolName: string | null = null;
  let toolInput: any = null;
  let toolPreview: any = null;

  const promptLower = run.input.toLowerCase();
  if (promptLower.startsWith("read ") || promptLower.startsWith("file.read ")) {
    toolName = "file.read";
    const filePath = run.input.substring(run.input.indexOf(" ") + 1).trim();
    toolInput = { path: filePath };
    toolPreview = { path: filePath };
  } else if (promptLower.startsWith("write ") || promptLower.startsWith("file.write ")) {
    toolName = "file.write";
    const remaining = run.input.substring(run.input.indexOf(" ") + 1).trim();
    const firstSpace = remaining.indexOf(" ");
    let filePath = remaining;
    let content = "Hello Zora";
    if (firstSpace !== -1) {
      filePath = remaining.substring(0, firstSpace).trim();
      content = remaining.substring(firstSpace + 1).trim();
      if (content.startsWith('"') && content.endsWith('"')) {
        content = content.slice(1, -1);
      }
    }
    toolInput = { path: filePath, content };
    toolPreview = { path: filePath, content };
  } else if (promptLower.startsWith("run ") || promptLower.startsWith("shell.run ") || promptLower.startsWith("exec ")) {
    toolName = "shell.run";
    const command = run.input.substring(run.input.indexOf(" ") + 1).trim();
    toolInput = { command };
    toolPreview = { command };
  }

  if (!toolName) {
    runRepository.updateRunStatus(run.runId, "completed");
    if (run.skillActivationId) {
      skillRepository.completeSkillActivation(run.skillActivationId, "completed");
    }
    await sendEvent(run, "run.completed", { status: "completed" }, "system");
    activeRuns.delete(run.runId);
    return;
  }

  const tool = toolRegistry.getTool(toolName);
  const risk = tool ? tool.risk : "low";

  // 7. Policy Evaluation
  const decision = policyEngine.evaluate(toolName, risk, run.privacyMode);
  const toolCallId = `tool_${Math.random().toString(36).substring(2, 9)}`;
  run.toolCallId = toolCallId;

  // Insert tool call into DB as requested
  toolCallRepository.addToolCall(toolCallId, run.runId, toolName, toolInput, risk, run.activatedSkillId);

  if (decision === "requires_approval") {
    const approvalId = `appr_${Math.random().toString(36).substring(2, 9)}`;
    run.approvalId = approvalId;
    run.status = "paused_for_approval";
    
    // Save pending approval to DB
    approvalRepository.addApproval(approvalId, run.runId, toolCallId, `Agent 计划执行工具 ${toolName}`, {
      toolName,
      risk,
      ...toolPreview
    });
    
    // Update run status in SQLite
    runRepository.updateRunStatus(run.runId, "waiting_for_approval");

    await sendEvent(run, "tool.requested", {
      tool_call_id: toolCallId,
      tool_name: toolName,
      risk,
      requires_approval: true,
      skill_id: run.activatedSkillId || null,
      preview: toolPreview
    }, "system");

    await sendEvent(run, "run.status_changed", { status: "waiting_for_approval" }, "system");

    await sendEvent(run, "approval.requested", {
      approval_id: approvalId,
      tool_call_id: toolCallId,
      risk,
      summary: `Agent 计划执行工具 ${toolName}`,
      details: toolPreview
    }, "system");
  } else {
    // Auto approved: execute immediately
    await sendEvent(run, "tool.requested", {
      tool_call_id: toolCallId,
      tool_name: toolName,
      risk,
      requires_approval: false,
      skill_id: run.activatedSkillId || null,
      preview: toolPreview
    }, "system");

    await sendEvent(run, "tool.started", { tool_call_id: toolCallId }, "tool");

    let result: any;
    let status: "completed" | "failed" = "completed";
    try {
      if (!tool) throw new Error(`Tool ${toolName} not found in registry`);
      result = await tool.execute(toolInput);
    } catch (err: any) {
      result = { error: err.message || "Execution failed" };
      status = "failed";
    }

    // Complete in DB
    toolCallRepository.completeToolCall(toolCallId, result, status);

    await sendEvent(run, status === "completed" ? "tool.completed" : "tool.failed", {
      tool_call_id: toolCallId,
      result
    }, "tool");

    // Final assistant reply
    const finalMsgId = `msg_${run.runId}_${msgIndex + 1}`;
    await sendEvent(run, "message.started", { message_id: finalMsgId, role: "assistant" });
    const successReply = status === "completed" 
      ? `工具 ${toolName} 执行成功。结果：\n\`\`\`json\n${JSON.stringify(result, null, 2)}\n\`\`\``
      : `工具 ${toolName} 执行失败。错误：${result.error}`;
    
    const chunks = successReply.split(/(?=。|！|，|\n| )/);
    for (const chunk of chunks) {
      await sendEvent(run, "message.delta", {
        message_id: finalMsgId,
        role: "assistant",
        delta: chunk
      });
      await new Promise(r => setTimeout(r, 50));
    }
    await sendEvent(run, "message.completed", { message_id: finalMsgId });
    
    // Save final message to SQLite
    messageRepository.addMessage(finalMsgId, run.runId, "assistant", { text: successReply });

    // Run completed
    runRepository.updateRunStatus(run.runId, "completed");
    if (run.skillActivationId) {
      skillRepository.completeSkillActivation(run.skillActivationId, "completed");
    }
    await sendEvent(run, "run.completed", { status: "completed" }, "system");
    activeRuns.delete(run.runId);
  }
}

async function resumeRunFlow(run: ActiveRun, approved: boolean) {
  run.status = "running";
  
  // Update status in SQLite
  runRepository.updateRunStatus(run.runId, "running");

  // Update approval in DB
  if (run.approvalId) {
    approvalRepository.resolveApproval(run.approvalId, approved ? "approved" : "denied");
  }

  // Send approval result
  await sendEvent(run, "approval.resolved", {
    approval_id: run.approvalId,
    decision: approved ? "approved" : "denied"
  }, "system");
  
  await sendEvent(run, "run.status_changed", { status: "running" }, "system");
  
  if (approved) {
    // Tool Started
    await sendEvent(run, "tool.started", { tool_call_id: run.toolCallId }, "tool");
    
    // Fetch tool call detail from DB to run
    const toolCallRecord = db.select().from(toolCalls).where(eq(toolCalls.id, run.toolCallId || "")).all()[0];
    let result: any;
    let status: "completed" | "failed" = "completed";

    if (toolCallRecord) {
      const toolName = toolCallRecord.toolName;
      const toolInput = JSON.parse(toolCallRecord.inputJson);
      const tool = toolRegistry.getTool(toolName);
      try {
        if (!tool) throw new Error(`Tool ${toolName} not found in registry`);
        result = await tool.execute(toolInput);
      } catch (err: any) {
        result = { error: err.message || "Execution failed" };
        status = "failed";
      }
    } else {
      result = { error: "Tool call record not found" };
      status = "failed";
    }
    
    // Update DB
    if (run.toolCallId) {
      toolCallRepository.completeToolCall(run.toolCallId, result, status);
    }

    // Tool Completed / Failed
    await sendEvent(run, status === "completed" ? "tool.completed" : "tool.failed", {
      tool_call_id: run.toolCallId,
      result
    }, "tool");
    
    // Final assistant reply
    const historyRows = db.select()
      .from(messages)
      .where(eq(messages.runId, run.runId))
      .all();
    const msgIndex = historyRows.length + 1;
    const finalMsgId = `msg_${run.runId}_${msgIndex}`;
    
    await sendEvent(run, "message.started", { message_id: finalMsgId, role: "assistant" });
    const successReply = status === "completed" 
      ? `工具执行成功。结果：\n\`\`\`json\n${JSON.stringify(result, null, 2)}\n\`\`\``
      : `工具执行失败。错误：${result.error}`;
    const chunks = successReply.split(/(?=。|！|，|\n| )/);
    for (const chunk of chunks) {
      await sendEvent(run, "message.delta", {
        message_id: finalMsgId,
        role: "assistant",
        delta: chunk
      });
      await new Promise(r => setTimeout(r, 50));
    }
    await sendEvent(run, "message.completed", { message_id: finalMsgId });
    
    // Save final message to SQLite
    messageRepository.addMessage(finalMsgId, run.runId, "assistant", { text: successReply });

    // Run completed
    runRepository.updateRunStatus(run.runId, "completed");
    if (run.skillActivationId) {
      skillRepository.completeSkillActivation(run.skillActivationId, "completed");
    }
    await sendEvent(run, "run.completed", { status: "completed" }, "system");
  } else {
    // Tool Denied in DB
    if (run.toolCallId) {
      toolCallRepository.completeToolCall(run.toolCallId, { error: "User denied execution." }, "denied");
    }

    // Tool Denied event
    await sendEvent(run, "tool.denied", {
      tool_call_id: run.toolCallId,
      reason: "User denied execution permission."
    }, "system");
    
    // Final assistant reply
    const historyRows = db.select()
      .from(messages)
      .where(eq(messages.runId, run.runId))
      .all();
    const msgIndex = historyRows.length + 1;
    const finalMsgId = `msg_${run.runId}_${msgIndex}`;

    await sendEvent(run, "message.started", { message_id: finalMsgId, role: "assistant" });
    const cancelReply = "命令已被拒绝。我已停止该操作。";
    for (const chunk of cancelReply.split(/(?=。| )/)) {
      await sendEvent(run, "message.delta", {
        message_id: finalMsgId,
        role: "assistant",
        delta: chunk
      });
      await new Promise(r => setTimeout(r, 50));
    }
    await sendEvent(run, "message.completed", { message_id: finalMsgId });
    
    // Save final message to SQLite
    messageRepository.addMessage(finalMsgId, run.runId, "assistant", { text: cancelReply });

    // Run failed/cancelled
    runRepository.updateRunStatus(run.runId, "failed");
    if (run.skillActivationId) {
      skillRepository.completeSkillActivation(run.skillActivationId, "failed");
    }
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
