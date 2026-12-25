import { sqlite } from "../database/db";
import { eventRepository } from "../database/repository";
import {
  DEFAULT_REPLAY_LIMIT,
  EventScopeSchema,
  EventSourceSchema,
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

type ReplaySnapshotResult =
  | {
      ok: true;
      events: ZoraEvent[];
      highWatermark: number;
      throughSeq: number;
      lastReturnedSeq: number | null;
      nextFromSeq: number;
      hasMore: boolean;
    }
  | {
      ok: false;
      events: ZoraEvent[];
      code: ReplayErrorCode;
      message: string;
      highWatermark: number | null;
      throughSeq: number | null;
      expectedSeq?: number;
      actualSeq?: number | null;
    };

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
  highWatermark?: number | null;
  expectedSeq?: number;
  actualSeq?: number | null;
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
      high_watermark: args.highWatermark ?? null,
      last_returned_seq: null,
      next_from_seq: null,
      returned_count: 0,
      has_more: false,
      ok: false,
      error: {
        code: args.code,
        message: args.message,
        ...(args.expectedSeq !== undefined
          ? { expected_seq: args.expectedSeq }
          : {}),
        ...(args.actualSeq !== undefined ? { actual_seq: args.actualSeq } : {})
      }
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

  if (version !== 2) {
    deps.send(
      ws,
      createReplayErrorEvent({
        commandId: cmd.command_id,
        rawPayload: raw,
        code: "UNSUPPORTED_REPLAY_VERSION",
        message: `Unsupported replay_version: ${String(version)}`,
        scope
      }) as unknown as Record<string, unknown>
    );
    return;
  }

  const rawRunId = raw["run_id"];
  if (typeof rawRunId !== "string" || rawRunId.trim().length === 0) {
    deps.send(
      ws,
      createReplayErrorEvent({
        commandId: cmd.command_id,
        rawPayload: raw,
        code: "INVALID_INPUT",
        message: "run_id must be a non-empty string",
        scope
      }) as unknown as Record<string, unknown>
    );
    return;
  }
  const runId = rawRunId;

  const rawFromSeq = raw["from_seq"];
  let fromSeq = 1;
  if (rawFromSeq !== undefined) {
    if (
      typeof rawFromSeq !== "number" ||
      !Number.isSafeInteger(rawFromSeq) ||
      rawFromSeq < 1
    ) {
      deps.send(
        ws,
        createReplayErrorEvent({
          commandId: cmd.command_id,
          rawPayload: raw,
          code: "INVALID_INPUT",
          message: "from_seq must be a safe integer >= 1",
          scope
        }) as unknown as Record<string, unknown>
      );
      return;
    }
    fromSeq = rawFromSeq;
  }

  const rawLimit = raw["limit"];
  let effectiveLimit = DEFAULT_REPLAY_LIMIT;
  if (rawLimit !== undefined) {
    if (
      typeof rawLimit !== "number" ||
      !Number.isSafeInteger(rawLimit) ||
      rawLimit < 1
    ) {
      deps.send(
        ws,
        createReplayErrorEvent({
          commandId: cmd.command_id,
          rawPayload: raw,
          code: "INVALID_INPUT",
          message: "limit must be a safe integer >= 1",
          scope,
          fromSeq
        }) as unknown as Record<string, unknown>
      );
      return;
    }
    effectiveLimit = Math.min(rawLimit, MAX_REPLAY_LIMIT);
  }

  const rawThrough = raw["through_seq"];
  let requestedThroughSeq: number | null = null;
  if (rawThrough !== undefined && rawThrough !== null) {
    if (
      typeof rawThrough !== "number" ||
      !Number.isSafeInteger(rawThrough) ||
      rawThrough < 0
    ) {
      deps.send(
        ws,
        createReplayErrorEvent({
          commandId: cmd.command_id,
          rawPayload: raw,
          code: "INVALID_INPUT",
          message: "through_seq must be null or a safe integer >= 0",
          scope,
          fromSeq
        }) as unknown as Record<string, unknown>
      );
      return;
    }
    requestedThroughSeq = rawThrough;
    if (requestedThroughSeq >= 1 && requestedThroughSeq < fromSeq) {
      deps.send(
        ws,
        createReplayErrorEvent({
          commandId: cmd.command_id,
          rawPayload: raw,
          code: "INVALID_INPUT",
          message: "through_seq must be >= from_seq when non-zero",
          scope,
          fromSeq,
          throughSeq: requestedThroughSeq
        }) as unknown as Record<string, unknown>
      );
      return;
    }
    if (requestedThroughSeq === 0 && fromSeq > 1) {
      deps.send(
        ws,
        createReplayErrorEvent({
          commandId: cmd.command_id,
          rawPayload: raw,
          code: "INVALID_INPUT",
          message: "through_seq = 0 is only valid when from_seq = 1",
          scope,
          fromSeq,
          throughSeq: 0
        }) as unknown as Record<string, unknown>
      );
      return;
    }
  }

  const result = sqlite.transaction((): ReplaySnapshotResult => {
    const runRow = sqlite
      .query<{ id: string }, [string]>("SELECT id FROM runs WHERE id = ?")
      .get(runId);
    if (!runRow) {
      return {
        ok: false,
        events: [],
        code: "RUN_NOT_FOUND",
        message: `Run not found: ${runId}`,
        highWatermark: null,
        throughSeq: requestedThroughSeq
      };
    }

    const stats = sqlite
      .query<
        { high_watermark: number; total_count: number; min_seq: number | null },
        [string]
      >(
        `SELECT COALESCE(MAX(seq), 0) AS high_watermark,
                COUNT(*) AS total_count,
                MIN(seq) AS min_seq
         FROM event_log
         WHERE run_id = ?`
      )
      .get(runId);
    const highWatermark = stats?.high_watermark ?? 0;
    const totalCount = stats?.total_count ?? 0;
    const minSeq = stats?.min_seq ?? null;

    if (totalCount > 0 && (minSeq === null || minSeq <= 0)) {
      return {
        ok: false,
        events: [],
        code: "HISTORY_GAP",
        message: `Corrupted event_log sequence starting at ${String(minSeq)}`,
        highWatermark,
        throughSeq: requestedThroughSeq ?? highWatermark,
        expectedSeq: 1,
        actualSeq: minSeq
      };
    }

    if (requestedThroughSeq !== null) {
      if (requestedThroughSeq > highWatermark) {
        return {
          ok: false,
          events: [],
          code: "INVALID_INPUT",
          message: `through_seq (${requestedThroughSeq}) exceeds high_watermark (${highWatermark})`,
          highWatermark,
          throughSeq: requestedThroughSeq
        };
      }
      if (requestedThroughSeq === 0 && highWatermark !== 0) {
        return {
          ok: false,
          events: [],
          code: "INVALID_INPUT",
          message: `through_seq = 0 is invalid when high_watermark is ${highWatermark}`,
          highWatermark,
          throughSeq: 0
        };
      }
    }

    const effectiveThroughSeq = requestedThroughSeq ?? highWatermark;

    if (fromSeq > highWatermark + 1) {
      return {
        ok: false,
        events: [],
        code: "CURSOR_AHEAD",
        message: `from_seq (${fromSeq}) is ahead of high_watermark (${highWatermark})`,
        highWatermark,
        throughSeq: effectiveThroughSeq
      };
    }

    if (fromSeq > effectiveThroughSeq + 1) {
      return {
        ok: false,
        events: [],
        code: "INVALID_INPUT",
        message: `from_seq (${fromSeq}) exceeds through_seq + 1 (${effectiveThroughSeq + 1})`,
        highWatermark,
        throughSeq: effectiveThroughSeq
      };
    }

    if (fromSeq > 1) {
      const prefix = sqlite
        .query<
          {
            cnt: number;
            distinct_cnt: number;
            min_seq: number | null;
            max_seq: number | null;
          },
          [string, number]
        >(
          `SELECT COUNT(*) AS cnt,
                  COUNT(DISTINCT seq) AS distinct_cnt,
                  MIN(seq) AS min_seq,
                  MAX(seq) AS max_seq
           FROM event_log
           WHERE run_id = ? AND seq < ?`
        )
        .get(runId, fromSeq);
      const expectedCount = fromSeq - 1;
      if (
        !prefix ||
        prefix.cnt !== expectedCount ||
        prefix.distinct_cnt !== expectedCount ||
        prefix.min_seq !== 1 ||
        prefix.max_seq !== expectedCount
      ) {
        const prefixRows = sqlite
          .query<{ seq: number }, [string, number]>(
            "SELECT seq FROM event_log WHERE run_id = ? AND seq < ? ORDER BY seq ASC"
          )
          .all(runId, fromSeq);
        let expectedSeq = 1;
        let actualSeq: number | null = null;
        for (const row of prefixRows) {
          if (row.seq !== expectedSeq) {
            actualSeq = row.seq;
            break;
          }
          expectedSeq += 1;
        }
        if (actualSeq === null) {
          const nextStored = sqlite
            .query<{ seq: number }, [string, number]>(
              "SELECT seq FROM event_log WHERE run_id = ? AND seq >= ? ORDER BY seq ASC LIMIT 1"
            )
            .get(runId, expectedSeq);
          actualSeq = nextStored?.seq ?? null;
        }
        return {
          ok: false,
          events: [],
          code: "HISTORY_GAP",
          message: `History gap detected in prefix before seq ${fromSeq}`,
          highWatermark,
          throughSeq: effectiveThroughSeq,
          expectedSeq,
          actualSeq
        };
      }
    }

    if (fromSeq === effectiveThroughSeq + 1) {
      return {
        ok: true,
        events: [],
        highWatermark,
        throughSeq: effectiveThroughSeq,
        lastReturnedSeq: null,
        nextFromSeq: fromSeq,
        hasMore: false
      };
    }

    const rows = sqlite
      .query<EventLogRow, [string, number, number, number]>(
        `SELECT id, run_id, thread_id, seq, type, source, scope, trace_id, parent_event_id, payload_json, created_at
         FROM event_log
         WHERE run_id = ? AND seq >= ? AND seq <= ?
         ORDER BY seq ASC, id ASC
         LIMIT ?`
      )
      .all(runId, fromSeq, effectiveThroughSeq, effectiveLimit + 1);

    const contiguous: ZoraEvent[] = [];
    let expectedSeq = fromSeq;
    for (const row of rows) {
      if (row.seq < expectedSeq) {
        if (contiguous.at(-1)?.seq === row.seq) {
          contiguous.pop();
        }
        return {
          ok: false,
          events: contiguous,
          code: "HISTORY_GAP",
          message: `Duplicate sequence ${row.seq} detected in event_log`,
          highWatermark,
          throughSeq: effectiveThroughSeq,
          expectedSeq: row.seq,
          actualSeq: row.seq
        };
      }
      if (row.seq > expectedSeq) {
        return {
          ok: false,
          events: contiguous,
          code: "HISTORY_GAP",
          message: `Missing sequence ${expectedSeq} before ${row.seq} in event_log`,
          highWatermark,
          throughSeq: effectiveThroughSeq,
          expectedSeq,
          actualSeq: row.seq
        };
      }
      if (contiguous.length < effectiveLimit) {
        try {
          contiguous.push(decodeRow(row));
        } catch {
          // Do not expose stored payloads or advance past an undecodable event.
          return {
            ok: false,
            events: contiguous,
            code: "HISTORY_GAP",
            message: `Cannot decode event_log sequence ${row.seq}`,
            highWatermark,
            throughSeq: effectiveThroughSeq,
            expectedSeq,
            actualSeq: row.seq
          };
        }
        expectedSeq += 1;
      } else {
        break;
      }
    }

    if (contiguous.length < effectiveLimit && expectedSeq <= effectiveThroughSeq) {
      return {
        ok: false,
        events: contiguous,
        code: "HISTORY_GAP",
        message: `Missing sequence ${expectedSeq} before through_seq ${effectiveThroughSeq}`,
        highWatermark,
        throughSeq: effectiveThroughSeq,
        expectedSeq,
        actualSeq: null
      };
    }

    const lastReturnedSeq = contiguous.at(-1)!.seq;
    return {
      ok: true,
      events: contiguous,
      highWatermark,
      throughSeq: effectiveThroughSeq,
      lastReturnedSeq,
      nextFromSeq: lastReturnedSeq + 1,
      hasMore: lastReturnedSeq < effectiveThroughSeq
    };
  })();

  for (const evt of result.events) {
    deps.send(ws, { ...evt, is_replay: true, command_id: cmd.command_id });
  }

  if (result.ok) {
    deps.send(
      ws,
      createReplayResponseEvent(
        {
          command_id: cmd.command_id,
          run_id: runId,
          from_seq: fromSeq,
          through_seq: result.throughSeq,
          high_watermark: result.highWatermark,
          last_returned_seq: result.lastReturnedSeq,
          next_from_seq: result.nextFromSeq,
          returned_count: result.events.length,
          has_more: result.hasMore,
          ok: true
        },
        scope
      ) as unknown as Record<string, unknown>
    );
  } else {
    const lastReturned = result.events.at(-1)?.seq ?? null;
    deps.send(
      ws,
      createReplayResponseEvent(
        {
          command_id: cmd.command_id,
          run_id: runId,
          from_seq: fromSeq,
          through_seq: result.throughSeq,
          high_watermark: result.highWatermark,
          last_returned_seq: lastReturned,
          next_from_seq: lastReturned !== null ? lastReturned + 1 : null,
          returned_count: result.events.length,
          has_more: false,
          ok: false,
          error: {
            code: result.code,
            message: result.message,
            ...(result.expectedSeq !== undefined
              ? { expected_seq: result.expectedSeq }
              : {}),
            ...(result.actualSeq !== undefined
              ? { actual_seq: result.actualSeq }
              : {})
          }
        },
        scope
      ) as unknown as Record<string, unknown>
    );
  }
}
