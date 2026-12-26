import { EventSchema, MessageSchema } from "@ag-ui/core/schemas";
import type { ZoraEvent } from "./protocol";

/** Project a journal entry into the same validated frame for live delivery and replay. */
export function toAgUi(event: ZoraEvent) {
  const { type, payload: p, run_id: runId, thread_id: threadId } = event;
  const lifecycle = type === "run.started" || type === "run.completed" || type === "run.cancelled";
  const metadata: Record<string, unknown> = {
    eventId: event.event_id, seq: event.seq, runSeq: event.run_seq,
    ...(!lifecycle && { runId, threadId }),
    source: event.source, scope: event.scope, traceId: event.trace_id,
    parentEventId: event.parent_event_id, commandId: event.command_id ?? p?.command_id,
    isReplay: event.is_replay
  };
  function frame(fields: Record<string, unknown>, extra?: Record<string, unknown>) {
    return EventSchema.parse({ timestamp: event.created_at, ...fields, metadata: { ...metadata, ...extra } });
  }
  const messageId = p?.message_id;
  const toolCallId = p?.tool_call_id;
  switch (type) {
    case "run.started":
      return frame({ type: "RUN_STARTED", threadId, runId });
    case "run.completed":
      return frame({ type: "RUN_FINISHED", threadId, runId, outcome: { type: "success" } },
        { durationMs: p.duration_ms });
    case "run.cancelled":
      return frame({ type: "RUN_FINISHED", threadId, runId, outcome: { type: "cancelled" } },
        { reason: p.reason, interruptedMessageId: p.interrupted_message_id });
    case "run.failed":
      return frame({ type: "RUN_ERROR", message: p.error ?? "Run failed", code: p.code }, { durationMs: p.duration_ms });
    case "step.started":
    case "step.finished": {
      const { step_name: stepName, source: routeSource, ...rest } = p;
      return frame({ type: type === "step.started" ? "STEP_STARTED" : "STEP_FINISHED", stepName },
        { ...rest, routeSource });
    }
    case "message.started":
      return frame({ type: "TEXT_MESSAGE_START", messageId, role: p.role }, {
        attachments: p.attachments, remote: p.remote, privacyMode: p.privacy_mode,
        skillSelection: p.skill_selection, directImage: p.direct_image
      });
    case "message.delta":
      return frame({ type: "TEXT_MESSAGE_CONTENT", messageId, delta: p.delta }, { role: p.role });
    case "message.completed":
      return frame({ type: "TEXT_MESSAGE_END", messageId },
        { role: p.role, attachments: p.attachments, toolCallId, toolName: p.tool_name });
    case "reasoning.started":
      return frame({ type: "REASONING_START", messageId });
    case "reasoning.completed":
      return frame({ type: "REASONING_END", messageId });
    case "reasoning.message.started":
      return frame({ type: "REASONING_MESSAGE_START", messageId, role: "reasoning" });
    case "reasoning.message.delta":
      return frame({ type: "REASONING_MESSAGE_CONTENT", messageId, delta: p.delta });
    case "reasoning.message.completed":
      return frame({ type: "REASONING_MESSAGE_END", messageId });
    case "reasoning.encrypted":
      return frame({ type: "REASONING_ENCRYPTED_VALUE", subtype: p.subtype, entityId: p.entity_id, encryptedValue: p.encrypted_value });
    case "tool.requested":
      return frame({ type: "TOOL_CALL_START", toolCallId, toolCallName: p.tool_name, parentMessageId: messageId },
        { risk: p.risk, requiresApproval: p.requires_approval, skillId: p.skill_id,
          preview: p.preview, imageLayout: p.image_layout });
    case "tool.args_delta":
      return frame({ type: "TOOL_CALL_ARGS", toolCallId, delta: p.delta });
    case "tool.arguments_completed":
      return frame({ type: "TOOL_CALL_END", toolCallId });
    case "tool.completed":
    case "tool.failed":
    case "tool.denied":
      return frame({ type: "TOOL_CALL_RESULT", toolCallId, messageId, role: "tool",
        content: JSON.stringify(p.result ?? null) }, {
        toolName: p.tool_name, toolStatus: type.slice(5), durationMs: p.duration_ms, reason: p.reason
      });
    case "activity.snapshot":
      return frame({ type: "ACTIVITY_SNAPSHOT", messageId, activityType: p.activity_type,
        content: p.content, replace: true }, { toolCallId });
    case "activity.delta":
      return frame({ type: "ACTIVITY_DELTA", messageId, activityType: p.activity_type,
        patch: p.patch }, { toolCallId });
    default:
      return frame({ type: "CUSTOM", name: type, value: p });
  }
}

/** Only AG-UI frames cross the socket boundary, including management replies. */
export function encodeFrame(event: unknown): string {
  return JSON.stringify(toAgUi(event as ZoraEvent));
}

/** Build the primary AG-UI message for a conversation row. */
export function primaryMessage(id: string, role: string, data: Record<string, unknown>) {
  const { text, tool_call_id, tool_name, ...metadata } = data;
  return MessageSchema.parse({
    id, role, content: text,
    ...(role === "tool" && { toolCallId: tool_call_id }),
    metadata: { ...metadata, tool_name, ...(role !== "tool" && { tool_call_id }) }
  });
}
