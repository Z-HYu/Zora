import {
  createZoraEvent,
  type EventSource,
  type ZoraEvent,
  type ZoraEventType
} from "../events/protocol";
import { auditRepository, eventRepository } from "../database/repository";
import { sqlite } from "../database/db";
import { logger } from "../host/logger";
import { redactValue } from "../security/redact";

export type EventListener = (event: ZoraEvent) => void | Promise<void>;

export interface EventTransition {
  /** Synchronous SQLite mutations committed together with the event and audit. */
  persist: () => void;
  /** Mirror the committed state before notifying listeners or yielding. */
  apply: () => void;
}

export class EventBus {
  private seqByRun = new Map<string, number>();
  private listeners = new Set<EventListener>();

  constructor(private defaultSource: EventSource = "agent") {}

  subscribe(listener: EventListener): () => void {
    this.listeners.add(listener);
    return () => this.listeners.delete(listener);
  }

  /** Clears cached sequence state after a run and its event log are removed. */
  clearSeq(runId: string): void {
    this.seqByRun.delete(runId);
  }

  /** Overrides the next candidate sequence number for [runId]. */
  seedSeq(runId: string, nextSeq: number): void {
    this.seqByRun.set(runId, nextSeq);
  }

  /**
   * Reserves and returns the next candidate sequence number for [runId],
   * initializing from `event_log` when uncached.
   */
  getNextSeq(runId: string): number {
    const current = this.seqByRun.get(runId) ?? eventRepository.getNextSeq(runId);
    this.seqByRun.set(runId, current + 1);
    return current;
  }

  /**
   * Publishes an event to SQLite (unless `options.persist === false`) and then
   * notifies in-process subscribers.
   *
   * Persisted events allocate `seq` inside an immediate SQLite transaction
   * alongside optional `transition.persist()` and audit rows; `seqByRun`
   * advances only after commit so failures never leave sequence gaps.
   * Ephemeral events (`persist: false`) always use `seq = 0`, never touch
   * `event_log`, and never advance `seqByRun`.
   */
  async publish(
    type: ZoraEventType,
    payload: unknown,
    options: {
      runId: string;
      threadId?: string;
      source?: EventSource;
      traceId?: string;
      parentEventId?: string;
      persist?: boolean;
      audit?: boolean;
      transition?: EventTransition;
    }
  ): Promise<ZoraEvent> {
    const shouldAudit =
      options.audit === true ||
      type.startsWith("skill.") ||
      type.startsWith("tool.") ||
      type.startsWith("approval.") ||
      type.startsWith("policy.") ||
      type.startsWith("security.");
    const transition = options.transition;
    const source = options.source ?? this.defaultSource;

    let event: ZoraEvent;
    if (options.persist === false) {
      event = createZoraEvent(type, 0, payload, {
        runId: options.runId,
        threadId: options.threadId,
        source,
        traceId: options.traceId,
        parentEventId: options.parentEventId
      });
      if (transition || shouldAudit) {
        sqlite.transaction(() => {
          transition?.persist();
          if (shouldAudit) {
            auditRepository.addAuditEvent(
              options.runId,
              "user_local",
              type,
              redactValue(payload)
            );
          }
        }).immediate();
      }
      transition?.apply();
    } else {
      event = sqlite.transaction(() => {
        const dbNext = eventRepository.getNextSeq(options.runId);
        const cached = this.seqByRun.get(options.runId);
        const seq = cached !== undefined ? Math.max(cached, dbNext) : dbNext;
        const candidate = createZoraEvent(type, seq, payload, {
          runId: options.runId,
          threadId: options.threadId,
          source,
          traceId: options.traceId,
          parentEventId: options.parentEventId
        });
        transition?.persist();
        eventRepository.addEvent(candidate);
        if (shouldAudit) {
          auditRepository.addAuditEvent(
            options.runId,
            "user_local",
            type,
            redactValue(payload)
          );
        }
        return candidate;
      }).immediate();
      this.seqByRun.set(options.runId, event.seq + 1);
      transition?.apply();
    }

    for (const listener of this.listeners) {
      try {
        await listener(event);
      } catch {
        // Delivery failures must not roll back an already committed decision.
        logger.warn("events", "Event delivery to subscriber failed", {
          runId: options.runId, eventId: event.event_id, type
        });
      }
    }
    return event;
  }
}
