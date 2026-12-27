import { z } from "zod";

export const DomainIdSchema = z.string().regex(
  /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i,
  "Expected a UUID v4"
);

export const EventSourceSchema = z.enum(["user", "agent", "tool", "model", "system", "remote"]);
export type EventSource = z.infer<typeof EventSourceSchema>;

export const EventScopeSchema = z.enum(["local", "remote", "relay"]);
export type EventScope = z.infer<typeof EventScopeSchema>;

export const ContentPartSchema = z.union([
  z.object({ type: z.literal("text"), text: z.string(), intent: z.literal("image.generate").optional() }),
  z.object({
    type: z.literal("image"),
    uri: z.string().optional(),
    mime: z.string().optional(),
    name: z.string().optional(),
    path: z.string().optional(),
    size: z.number().optional(),
  }),
  z.object({ type: z.literal("audio"), uri: z.string(), mime: z.string() }),
  z.object({
    type: z.literal("file"),
    uri: z.string().optional(),
    mime: z.string().optional(),
    name: z.string().optional(),
    path: z.string().optional(),
    size: z.number().optional(),
  }),
  z.object({ type: z.literal("screen"), displayId: z.string().optional() }),
]);
export type ContentPart = z.infer<typeof ContentPartSchema>;

export const PrivacyModeSchema = z.enum(["local_only", "allow_lan", "allow_cloud"]);
export type PrivacyMode = z.infer<typeof PrivacyModeSchema>;

export const ZoraEventTypeSchema = z.enum([
  "plugin.reply", "plugin.stream",
  "thread.created",
  "thread.list_response",
  "thread.deleted",
  "thread.renamed",
  "thread.messages_response",
  "thread.history_removed",
  // Run lifecycle
  "run.started",
  "run.status_changed",
  "run.paused",
  "run.resumed",
  "run.cancelled",
  "run.completed",
  "run.failed",
  "run.model_changed",
  "run.list_response",
  // Step
  "step.started",
  "step.finished",
  // Message & model stream
  "message.started",
  "message.delta",
  "message.completed",
  "model.started",
  "model.delta",
  "model.completed",
  "model.failed",
  "model.list_response",
  "model.test_response",
  "model.add_response",
  // Reasoning stream (AG-UI)
  "reasoning.started",
  "reasoning.message.started",
  "reasoning.message.delta",
  "reasoning.message.completed",
  "reasoning.completed",
  "reasoning.encrypted",
  // Tool
  "tool.requested",
  "tool.args_delta",
  "tool.arguments_completed",
  "activity.snapshot",
  "activity.delta",
  "tool.approval_required",
  "tool.started",
  "tool.progress",
  "tool.completed",
  "tool.failed",
  "tool.denied",
  // Approval
  "approval.requested",
  "approval.updated",
  "approval.resolved",
  "approval.expired",
  "approval.list_response",
  // Skill
  "skill.matched",
  "skill.activated",
  "skill.loaded",
  "skill.permission_required",
  "skill.validation_failed",
  "skill.completed",
  "skill.list_response", "skill.response", "skill.changed", "skill.error",
  // A2UI / GenUI
  "ui.render_requested",
  "ui.action_requested",
  "ui.validation_failed",
  "ui.closed",
  // Policy, security & audit
  "policy.violation",
  "security.injection_hint",
  "security.status_response",
  "security.kill_changed",
  "security.policy_response",
  "security.error",
  "audit.export_response",
  // Context & memory
  "context.assembled",
  "context.compacted",
  "memory.written",
  "memory.deleted",
  "memory.searched",
  "memory.injected",
  "memory.list_response",
  "memory.search_response",
  "memory.write_response",
  "memory.delete_response",
  "memory.error",
  // Device & pairing
  "device.list_response",
  "device.pairing_started",
  "device.paired",
  "device.hello_ok",
  "device.revoked",
  "device.command_accepted",
  "device.command_rejected",
  "device.error",
  // System & replay control
  "command.ack",
  "system.capabilities",
  "events.replay_response",
  // Generic error
  "error",
]);
export type ZoraEventType = z.infer<typeof ZoraEventTypeSchema>;

export const ZoraEventSchema = z.object({
  schema_version: z.literal("zora.event.v1"),
  event_id: DomainIdSchema,
  type: ZoraEventTypeSchema,
  run_id: DomainIdSchema.optional(),
  thread_id: DomainIdSchema.optional(),
  run_seq: z.number().int().positive().safe().optional(),
  seq: z.number().int().nonnegative(),
  created_at: z.number().int(),
  source: EventSourceSchema,
  scope: EventScopeSchema,
  trace_id: z.string().optional(),
  parent_event_id: DomainIdSchema.optional(),
  is_replay: z.boolean().optional(),
  command_id: z.string().optional(),
  payload: z.any(),
}).refine(event => !event.run_id || event.seq === 0 || event.run_seq !== undefined, {
  path: ["run_seq"],
  message: "Persisted run events require a thread-local run_seq"
});
export type ZoraEvent = z.infer<typeof ZoraEventSchema>;

/** Default page size for Replay V2 requests when `limit` is omitted. */
export const DEFAULT_REPLAY_LIMIT = 500;
/** Hard upper bound enforced by the Runtime for Replay V2 page sizes. */
export const MAX_REPLAY_LIMIT = 1000;

export const RuntimeCapabilitiesSchema = z.object({
  replay_versions: z.array(z.number().int().positive()),
  default_replay_limit: z.number().int().positive(),
  max_replay_limit: z.number().int().positive(),
});
export type RuntimeCapabilities = z.infer<typeof RuntimeCapabilitiesSchema>;

/** Advertised Runtime sync/replay capabilities sent on connect and `/health`. */
export const RUNTIME_CAPABILITIES = {
  replay_versions: [2],
  default_replay_limit: DEFAULT_REPLAY_LIMIT,
  max_replay_limit: MAX_REPLAY_LIMIT,
} as const;

export const ReplayErrorCodeSchema = z.enum([
  "INVALID_INPUT",
  "UNSUPPORTED_REPLAY_VERSION",
  "FORBIDDEN",
  "RUN_NOT_FOUND",
  "CURSOR_AHEAD",
  "HISTORY_GAP",
  "INTERNAL_ERROR",
]);
export type ReplayErrorCode = z.infer<typeof ReplayErrorCodeSchema>;

export const EventsReplayV2RequestSchema = z.object({
  run_id: DomainIdSchema,
  from_seq: z.number().int().safe().min(1).optional(),
  limit: z.number().int().safe().min(1).optional(),
  through_seq: z.number().int().safe().min(0).nullable().optional(),
  replay_version: z.literal(2),
});
export type EventsReplayV2Request = z.infer<typeof EventsReplayV2RequestSchema>;

export const EventsReplayResponsePayloadSchema = z.object({
  command_id: z.string(),
  run_id: z.string(),
  from_seq: z.number().int().nullable(),
  through_seq: z.number().int().nullable(),
  high_watermark: z.number().int().nullable(),
  last_returned_seq: z.number().int().nullable(),
  next_from_seq: z.number().int().nullable(),
  returned_count: z.number().int().nonnegative(),
  has_more: z.boolean(),
  ok: z.boolean(),
  error: z
    .object({
      code: ReplayErrorCodeSchema,
      message: z.string(),
      expected_seq: z.number().int().optional(),
      actual_seq: z.number().int().nullable().optional(),
    })
    .optional(),
});
export type EventsReplayResponsePayload = z.infer<
  typeof EventsReplayResponsePayloadSchema
>;

export const ZoraCommandTypeSchema = z.enum([
  "plugin.open", "plugin.start", "plugin.cancel",
  "thread.create",
  "thread.list",
  "thread.delete",
  "thread.rename",
  "thread.messages",
  "run.create",
  "run.list",
  "run.cancel",
  "run.pause",
  "run.resume",
  "run.model.set",
  "approval.resolve",
  "approval.list",
  "model.list",
  "model.test",
  "model.add",
  "model.update",
  "model.activate",
  "model.delete",
  "skill.list",
  "skill.toggle", "skill.configure", "skill.detail", "skill.rescan", "skill.match.preview",
  "skill.import.preview", "skill.import.cancel", "skill.import.commit", "skill.rollback", "skill.uninstall",
  "artifact.reveal",
  "ui.action",
  "system.capabilities",
  "events.replay",
  "device.list",
  "device.pairing.start",
  "device.pair",
  "device.hello",
  "device.revoke",
  "device.command",
  "security.status",
  "security.kill",
  "security.resume",
  "security.policy.get",
  "security.policy.set",
  "audit.export",
  "memory.list",
  "memory.search",
  "memory.write",
  "memory.delete",
]);
export type ZoraCommandType = z.infer<typeof ZoraCommandTypeSchema>;

export const ZoraCommandSchema = z.object({
  // Presentation metadata only. Never use this for authorization or routing.
  locale: z.string().max(64).optional(),
  command_id: z.string(),
  type: ZoraCommandTypeSchema,
  created_at: z.number().int(),
  actor_id: z.string(),
  target_device_id: z.string(),
  payload: z.any(),
});
export type ZoraCommand = z.infer<typeof ZoraCommandSchema>;

/** UI mutations whose errors must distinguish rejection from an uncertain outcome. */
export const WorkspaceCommandTypeSchema = z.enum([
  "thread.create", "thread.rename", "thread.delete", "run.create", "run.cancel",
  "run.pause", "run.resume", "run.model.set", "approval.resolve"
]);

/** Only these failures guarantee that run creation stopped before execution. */
export function runCreationRejection(error: unknown): string | undefined {
  if (!(error instanceof Error)) return undefined;
  const code = error.message;
  return code === "THREAD_BUSY" || code === "RUN_ALREADY_EXISTS" || code === "THREAD_DELETED"
    ? code : undefined;
}

/** Caller-only, transient correlation fields. Replay uses a separate envelope ID. */
export const CommandAckPayloadSchema = z.object({
  command_id: z.string(),
  command_type: WorkspaceCommandTypeSchema,
  thread_id: DomainIdSchema,
  run_id: DomainIdSchema.optional(),
  approval_id: DomainIdSchema.optional(),
  tool_call_id: DomainIdSchema.optional()
});
export type CommandAckPayload = z.infer<typeof CommandAckPayloadSchema>;

/** Acknowledges acceptance without consuming a persisted sequence or claiming completion. */
export function commandAck(payload: CommandAckPayload, scope: EventScope): ZoraEvent {
  return createZoraEvent("command.ack", 0, payload, { source: "system", scope });
}

// Helper functions to create events
export function createZoraEvent(
  type: ZoraEventType,
  seq: number,
  payload: any,
  options?: {
    runId?: string;
    threadId?: string;
    runSeq?: number;
    source?: EventSource;
    scope?: EventScope;
    traceId?: string;
    parentEventId?: string;
  }
): ZoraEvent {
  return {
    schema_version: "zora.event.v1",
    event_id: crypto.randomUUID(),
    type,
    run_id: options?.runId,
    thread_id: options?.threadId,
    run_seq: options?.runSeq,
    seq,
    created_at: Date.now(),
    source: options?.source ?? "agent",
    scope: options?.scope ?? "local",
    trace_id: options?.traceId,
    parent_event_id: options?.parentEventId,
    payload,
  };
}
