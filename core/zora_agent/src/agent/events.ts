import {
  createZoraEvent,
  type EventSource,
  type ZoraEvent,
  type ZoraEventType
} from "../events/protocol";
import { auditRepository, eventRepository } from "../database/repository";
import { toAgUi } from "../events/agui";
import { sqlite } from "../database/db";
import { logger } from "../host/logger";
import { redactValue } from "../security/redact";

export type EventListener = (event: ZoraEvent, encoded: string) => void | Promise<void>;

export interface EventTransition {
  /** Synchronous SQLite mutations committed together with the event and audit. */
  persist?: () => void;
  /** Mirror the committed state before notifying listeners or yielding. */
  apply?: () => void;
}

export class EventBus {
  private listeners = new Set<EventListener>();

  constructor(private defaultSource: EventSource = "agent") {}

  subscribe(listener: EventListener): () => void {
    this.listeners.add(listener);
    return () => this.listeners.delete(listener);
  }

  /**
   * Allocate the next persisted sequence and commit the event, transition and
   * audit together before notifying subscribers. Ephemeral events use seq 0.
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
    if (sqlite.inTransaction) throw new Error("Cannot publish inside an outer transaction");
    const shouldAudit =
      options.audit === true ||
      type.startsWith("skill.") ||
      type.startsWith("tool.") ||
      type.startsWith("approval.") ||
      type.startsWith("policy.") ||
      type.startsWith("security.");
    const { runId, transition } = options;
    const persist = options.persist !== false;
    const publishEvent = () => {
      const { threadId, runSeq, seq } = eventRepository.getNextPosition(runId);
      const event = createZoraEvent(type, persist ? seq : 0, payload, {
        runId,
        threadId: options.threadId ?? threadId,
        runSeq,
        source: options.source ?? this.defaultSource,
        traceId: options.traceId,
        parentEventId: options.parentEventId
      });
      const frame = toAgUi(event);
      const encoded = JSON.stringify(frame);
      if (event.thread_id !== threadId) throw new Error("Invalid event thread");
      transition?.persist?.();
      if (persist) eventRepository.append(event, frame, encoded);
      if (shouldAudit) {
        auditRepository.addAuditEvent(runId, "user_local", type, redactValue(payload));
      }
      return { event, encoded };
    };
    const { event, encoded } = persist || transition || shouldAudit
      ? sqlite.transaction(publishEvent).immediate()
      : publishEvent();
    transition?.apply?.();

    for (const listener of this.listeners) {
      try {
        await listener(event, encoded);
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
