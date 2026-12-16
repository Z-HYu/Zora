import {
  createZoraEvent,
  type EventSource,
  type ZoraEvent,
  type ZoraEventType
} from "../events/protocol";
import { auditRepository, eventRepository } from "../database/repository";
import { redactValue } from "../security/redact";

export type EventListener = (event: ZoraEvent) => void | Promise<void>;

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

    if (options.persist !== false) {
      eventRepository.addEvent(event);
    }

    const shouldAudit =
      options.audit === true ||
      type.startsWith("tool.") ||
      type.startsWith("approval.") ||
      type.startsWith("policy.") ||
      type.startsWith("security.");
    if (shouldAudit) {
      auditRepository.addAuditEvent(
        options.runId,
        "user_local",
        type,
        redactValue(payload)
      );
    }

    for (const listener of this.listeners) {
      await listener(event);
    }
    return event;
  }
}
