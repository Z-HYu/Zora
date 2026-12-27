import { EventSchema } from "@ag-ui/core/schemas";
import { ZoraEventSchema } from "../../src/events/protocol";

/** Observe AG-UI frames through the domain predicates shared with journal tests. */
export function observeFrame(raw: string) {
  const json = JSON.parse(raw);
  if ("payload" in json || "zora" in json.metadata) throw new Error("Unexpected wire envelope");
  const e = EventSchema.parse(json);
  const m = e.metadata!;
  const types = {
    RUN_STARTED: "run.started", RUN_ERROR: "run.failed", STEP_STARTED: "step.started", STEP_FINISHED: "step.finished",
    TEXT_MESSAGE_START: "message.started", TEXT_MESSAGE_CONTENT: "message.delta", TEXT_MESSAGE_END: "message.completed",
    REASONING_START: "reasoning.started", REASONING_MESSAGE_START: "reasoning.message.started",
    REASONING_MESSAGE_CONTENT: "reasoning.message.delta", REASONING_MESSAGE_END: "reasoning.message.completed",
    REASONING_END: "reasoning.completed", TOOL_CALL_START: "tool.requested", TOOL_CALL_ARGS: "tool.args_delta",
    TOOL_CALL_END: "tool.arguments_completed", ACTIVITY_SNAPSHOT: "activity.snapshot", ACTIVITY_DELTA: "activity.delta"
  } as Record<string, string>;
  const type = e.type === "CUSTOM" ? e.name : e.type === "RUN_FINISHED" ?
    (e.outcome?.type === "cancelled" ? "run.cancelled" : "run.completed") :
    e.type === "TOOL_CALL_RESULT" ? "tool." + m["toolStatus"] : types[e.type];
  return ZoraEventSchema.parse({
    schema_version: "zora.event.v1", event_id: m["eventId"], type,
    run_id: json.runId ?? m["runId"], thread_id: json.threadId ?? m["threadId"], run_seq: m["runSeq"],
    seq: m["seq"], created_at: e.timestamp, source: m["source"], scope: m["scope"],
    trace_id: m["traceId"], parent_event_id: m["parentEventId"], command_id: m["commandId"], is_replay: m["isReplay"],
    payload: e.type === "CUSTOM" ? e.value : {
      message_id: json.messageId, role: json.role ?? m["role"], delta: json.delta,
      step_name: json.stepName, tool_call_id: json.toolCallId, tool_name: json.toolCallName ?? m["toolName"],
      reason: m["reason"], error: json.message, status: json.outcome?.type, interrupted_message_id: m["interruptedMessageId"]
    }
  });
}
