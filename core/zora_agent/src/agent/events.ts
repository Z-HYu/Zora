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

  seedSeq(runId: string, nextSeq: number): void {
    this.seqByRun.set(runId, nextSeq);
  }

  getNextSeq(runId: string): number {
    const current = this.seqByRun.get(runId) ?? 1;
    this.seqByRun.set(runId, current + 1);
    return current;
  }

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
    const seq = this.getNextSeq(options.runId);
    const event = createZoraEvent(type, seq, payload, {
      runId: options.runId,
      threadId: options.threadId,
      source: options.source ?? this.defaultSource,
      traceId: options.traceId,
      parentEventId: options.parentEventId
    });

    const shouldAudit =
      options.audit === true ||
      type.startsWith("skill.") ||
      type.startsWith("tool.") ||
      type.startsWith("approval.") ||
      type.startsWith("policy.") ||
      type.startsWith("security.");
    const persist = () => {
      if (options.persist !== false) eventRepository.addEvent(event);
      if (shouldAudit) {
        auditRepository.addAuditEvent(options.runId, "user_local", type, redactValue(payload));
      }
    };
    const transition = options.transition;
    if (transition) {
      try {
        sqlite.transaction(() => {
          transition.persist();
          persist();
        })();
      } catch (error) {
        // No event was committed or delivered. A retry must not create a sequence gap.
        this.seedSeq(options.runId, seq);
        throw error;
      }
      transition.apply();
    } else {
      persist();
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
