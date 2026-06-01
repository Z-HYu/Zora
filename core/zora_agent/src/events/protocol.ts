import { z } from "zod";

export const EventSourceSchema = z.enum(["user", "agent", "tool", "model", "system", "remote"]);
export type EventSource = z.infer<typeof EventSourceSchema>;

export const EventScopeSchema = z.enum(["local", "remote", "relay"]);
export type EventScope = z.infer<typeof EventScopeSchema>;

export const ContentPartSchema = z.union([
  z.object({ type: z.literal("text"), text: z.string() }),
  z.object({ type: z.literal("image"), uri: z.string(), mime: z.string() }),
  z.object({ type: z.literal("audio"), uri: z.string(), mime: z.string() }),
  z.object({ type: z.literal("file"), uri: z.string(), mime: z.string() }),
  z.object({ type: z.literal("screen"), displayId: z.string().optional() }),
]);
export type ContentPart = z.infer<typeof ContentPartSchema>;

export const PrivacyModeSchema = z.enum(["local_only", "allow_lan", "allow_cloud"]);
export type PrivacyMode = z.infer<typeof PrivacyModeSchema>;

export const ZoraEventSchema = z.object({
  schema_version: z.literal("zora.event.v1"),
  event_id: z.string(),
  type: z.string(),
  run_id: z.string().optional(),
  thread_id: z.string().optional(),
  seq: z.number().int().nonnegative(),
  created_at: z.number().int(),
  source: EventSourceSchema,
  scope: EventScopeSchema,
  trace_id: z.string().optional(),
  parent_event_id: z.string().optional(),
  payload: z.any(),
});
export type ZoraEvent = z.infer<typeof ZoraEventSchema>;

export const ZoraCommandSchema = z.object({
  command_id: z.string(),
  type: z.string(),
  created_at: z.number().int(),
  actor_id: z.string(),
  target_device_id: z.string(),
  payload: z.any(),
});
export type ZoraCommand = z.infer<typeof ZoraCommandSchema>;

// Helper functions to create events
export function createZoraEvent(
  type: string,
  seq: number,
  payload: any,
  options?: {
    runId?: string;
    threadId?: string;
    source?: EventSource;
    scope?: EventScope;
    traceId?: string;
    parentEventId?: string;
  }
): ZoraEvent {
  return {
    schema_version: "zora.event.v1",
    event_id: `evt_${Math.random().toString(36).substring(2, 15)}`,
    type,
    run_id: options?.runId,
    thread_id: options?.threadId,
    seq,
    created_at: Date.now(),
    source: options?.source ?? "agent",
    scope: options?.scope ?? "local",
    trace_id: options?.traceId,
    parent_event_id: options?.parentEventId,
    payload,
  };
}
