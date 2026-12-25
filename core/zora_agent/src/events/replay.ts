import { sqlite } from "../database/db";
import { eventRepository } from "../database/repository";
import {
  DEFAULT_REPLAY_LIMIT,
  EventScopeSchema,
  EventSourceSchema,
  EventsReplayV2RequestSchema,
  MAX_REPLAY_LIMIT,
  RUNTIME_CAPABILITIES,
  ZoraEventTypeSchema,
  createZoraEvent,
  type EventScope,
  type EventsReplayResponsePayload,
  type ReplayErrorCode,
  type ZoraEvent
} from "./protocol";

interface EventLogRow {
  id: string;
  run_id: string;
  thread_id: string | null;
  seq: number;
  type: string;
  source: string;
  scope: string;
  trace_id: string | null;
  parent_event_id: string | null;
  payload_json: string;
  created_at: number;
}

interface ReplayPage {
  events: ZoraEvent[];
  highWatermark: number | null;
  throughSeq: number | null;
  error?: EventsReplayResponsePayload["error"];
}

function decodeRow(row: EventLogRow): ZoraEvent {
  return {
    schema_version: "zora.event.v1",
    event_id: row.id,
    type: ZoraEventTypeSchema.parse(row.type),
    run_id: row.run_id || undefined,
    ...(row.thread_id ? { thread_id: row.thread_id } : {}),
    seq: row.seq,
    created_at: row.created_at,
    source: EventSourceSchema.parse(row.source),
    scope: EventScopeSchema.parse(row.scope),
    trace_id: row.trace_id ?? undefined,
    parent_event_id: row.parent_event_id ?? undefined,
    payload: JSON.parse(row.payload_json)
  };
}

/**
 * Builds a management event (`seq = 0`) advertising Runtime sync capabilities.
 *
 * Emitted immediately to authorized subscribers on WebSocket open and in
 * response to explicit `system.capabilities` commands.
 */
export function createCapabilitiesEvent(options?: {
  commandId?: string;
  scope?: EventScope;
}): ZoraEvent {
  return createZoraEvent(
    "system.capabilities",
    0,
    {
      ...(options?.commandId ? { command_id: options.commandId } : {}),
      capabilities: RUNTIME_CAPABILITIES
    },
    { source: "system", scope: options?.scope ?? "local" }
  );
}

/**
 * Returns `true` when [payload] explicitly requests a non-legacy replay
 * version (`replay_version !== undefined && replay_version !== 1`).
 */
export function isReplayV2Candidate(payload: unknown): boolean {
  if (!payload || typeof payload !== "object") return false;
  const version = (payload as Record<string, unknown>)["replay_version"];
  return version !== undefined && version !== 1;
}

/**
 * Wraps an `events.replay_response` payload in a `seq = 0` management event
 * with no top-level `run_id` so clients never mix it into run timelines.
 */
export function createReplayResponseEvent(
  payload: EventsReplayResponsePayload,
  scope: EventScope = "local"
): ZoraEvent {
  return createZoraEvent("events.replay_response", 0, payload, {
    source: "system",
    scope
  });
}

/** Builds a structured Replay V2 failure receipt (`ok: false`, `seq = 0`). */
export function createReplayErrorEvent(args: {
  commandId: string;
  rawPayload?: unknown;
  code: ReplayErrorCode;
  message: string;
  scope?: EventScope;
  fromSeq?: number | null;
  throughSeq?: number | null;
}): ZoraEvent {
  const raw =
    args.rawPayload && typeof args.rawPayload === "object"
      ? (args.rawPayload as Record<string, unknown>)
      : {};
  const runId = typeof raw["run_id"] === "string" ? raw["run_id"] : "";
  return createReplayResponseEvent(
    {
      command_id: args.commandId,
      run_id: runId,
      from_seq: args.fromSeq ?? null,
      through_seq: args.throughSeq ?? null,
      high_watermark: null,
      last_returned_seq: null,
      next_from_seq: null,
      returned_count: 0,
      has_more: false,
      ok: false,
      error: { code: args.code, message: args.message }
    },
    args.scope ?? "local"
  );
}

/**
 * Handles legacy V1 and paginated V2 `events.replay` commands.
 *
 * - Legacy V1 (`replay_version` omitted or `1`) streams matching events with
 *   `is_replay: true` and sends no `events.replay_response`.
 * - V2 (`replay_version === 2`) executes inside a single SQLite read
 *   transaction, fixes `through_seq` to the committed `high_watermark` when
 *   omitted, enforces contiguous sequence prefixes, streams any contiguous
 *   page events with `is_replay: true` and `command_id`, and finishes with an
 *   explicit `seq = 0` `events.replay_response` receipt.
 */
export function handleEventsReplay(
  ws: unknown,
  cmd: { command_id: string; payload?: unknown },
  deps: {
    send: (ws: unknown, frame: Record<string, unknown>) => void;
    scope?: EventScope;
  }
): void {
  const scope = deps.scope ?? "local";
  const raw =
    cmd.payload && typeof cmd.payload === "object"
      ? (cmd.payload as Record<string, unknown>)
      : {};
  const version = raw["replay_version"];

  if (version === undefined || version === 1) {
    const runId = typeof raw["run_id"] === "string" ? raw["run_id"] : "";
    const rawFrom = raw["from_seq"];
    const fromSeq =
      typeof rawFrom === "number" && Number.isFinite(rawFrom)
        ? Math.max(0, Math.trunc(rawFrom))
        : 0;
    const events = eventRepository.getEventsForRun(runId, fromSeq);
    for (const evt of events) {
      deps.send(ws, { ...evt, is_replay: true });
    }
    return;
  }

  const request = { commandId: cmd.command_id, rawPayload: raw, scope };
  if (version !== 2) {
    deps.send(ws, createReplayErrorEvent({
      ...request,
      code: "UNSUPPORTED_REPLAY_VERSION",
      message: `Unsupported replay_version: ${String(version)}`
    }));
    return;
  }

  const parsed = EventsReplayV2RequestSchema.safeParse(raw);
  if (!parsed.success) {
    const issue = parsed.error.issues[0]!;
    const field = issue.path[0];
    deps.send(ws, createReplayErrorEvent({
      ...request,
      code: "INVALID_INPUT",
      message: `Invalid ${field}: ${issue.message}`,
      fromSeq: field === "limit" || field === "through_seq" ? Number(raw["from_seq"] ?? 1) : null
    }));
    return;
  }

  const { run_id: runId, from_seq: fromSeq = 1, through_seq: requested = null } = parsed.data;
  const limit = Math.min(parsed.data.limit ?? DEFAULT_REPLAY_LIMIT, MAX_REPLAY_LIMIT);
  if (requested !== null && requested < fromSeq && !(requested === 0 && fromSeq === 1)) {
    deps.send(ws, createReplayErrorEvent({
      ...request,
      code: "INVALID_INPUT",
      message: "through_seq must cover from_seq or describe an empty history",
      fromSeq,
      throughSeq: requested
    }));
    return;
  }

  const result = sqlite.transaction((): ReplayPage => {
    const run = sqlite.query<{ highWatermark: number }, [string]>(
      `SELECT COALESCE((SELECT MAX(seq) FROM event_log WHERE run_id = runs.id), 0) AS highWatermark
       FROM runs WHERE id = ?`
    ).get(runId);
    if (!run) {
      return {
        events: [], highWatermark: null, throughSeq: requested,
        error: { code: "RUN_NOT_FOUND", message: `Run not found: ${runId}` }
      };
    }

    const { highWatermark } = run;
    const throughSeq = requested ?? highWatermark;
    const events: ZoraEvent[] = [];
    const page = { events, highWatermark, throughSeq };
    if (throughSeq > highWatermark || (throughSeq === 0 && highWatermark !== 0)) {
      return {
        ...page,
        error: {
          code: "INVALID_INPUT",
          message: `Invalid through_seq (${throughSeq}) for high_watermark (${highWatermark})`
        }
      };
    }
    if (fromSeq > highWatermark + 1) {
      return {
        ...page,
        error: { code: "CURSOR_AHEAD", message: `from_seq (${fromSeq}) is ahead of high_watermark (${highWatermark})` }
      };
    }

    const gap = (expected: number, actual: number | null, message: string): ReplayPage => ({
      ...page,
      error: { code: "HISTORY_GAP", message, expected_seq: expected, actual_seq: actual }
    });

    // With unique positive sequences, the prefix is complete exactly when it
    // contains fromSeq - 1 entries. Locate the first gap only on a mismatch.
    if (fromSeq > 1) {
      const prefix = sqlite.query<{ count: number }, [string, number]>(
        "SELECT COUNT(*) AS count FROM event_log WHERE run_id = ? AND seq < ?"
      ).get(runId, fromSeq);
      if (prefix?.count !== fromSeq - 1) {
        const missing = sqlite.query<{ expected: number; actual: number }, [string]>(
          `SELECT * FROM (
             SELECT ROW_NUMBER() OVER (ORDER BY seq) AS expected, seq AS actual
             FROM event_log WHERE run_id = ?
           ) WHERE expected != actual LIMIT 1`
        ).get(runId)!;
        return gap(missing.expected, missing.actual, `History gap before seq ${fromSeq}`);
      }
    }

    const rows = sqlite.query<EventLogRow, [string, number, number, number]>(
      `SELECT id, run_id, thread_id, seq, type, source, scope, trace_id, parent_event_id, payload_json, created_at
       FROM event_log
       WHERE run_id = ? AND seq BETWEEN ? AND ?
       ORDER BY seq LIMIT ?`
    ).all(runId, fromSeq, throughSeq, limit + 1);

    let expected = fromSeq;
    for (const row of rows) {
      if (row.seq !== expected) {
        return gap(expected, row.seq, `Missing sequence ${expected} before ${row.seq}`);
      }
      // Check the next sequence at the page boundary without decoding it.
      if (events.length === limit) break;
      try {
        events.push(decodeRow(row));
      } catch {
        return gap(expected, row.seq, `Cannot decode event_log sequence ${row.seq}`);
      }
      expected++;
    }
    if (events.length < limit && expected <= throughSeq) {
      return gap(expected, null, `Missing sequence ${expected} before through_seq ${throughSeq}`);
    }
    return page;
  })();

  const { events, highWatermark, throughSeq, error } = result;
  for (const event of events) {
    deps.send(ws, { ...event, is_replay: true, command_id: cmd.command_id });
  }

  const last = events.at(-1)?.seq ?? null;
  deps.send(ws, createReplayResponseEvent({
    command_id: cmd.command_id,
    run_id: runId,
    from_seq: fromSeq,
    through_seq: throughSeq,
    high_watermark: highWatermark,
    last_returned_seq: last,
    next_from_seq: last !== null ? last + 1 : error ? null : fromSeq,
    returned_count: events.length,
    has_more: !error && last !== null && throughSeq !== null && last < throughSeq,
    ok: !error,
    ...(error ? { error } : {})
  }, scope));
}
