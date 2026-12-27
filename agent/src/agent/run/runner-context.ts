import type { EventBus, EventTransition } from "../../events/bus";
import type { ZoraEvent, ZoraEventType } from "../../events/protocol";
import type { ManagementTurn } from "../../tools/selfManagement";
import type { RouteResult } from "../routing/task-router";
import type { AgentMessage, RunState, ToolCallRequest } from "./state";
import { runStore } from "./store";

/** Dependencies and optional controls shared by runs owned by one AgentRunner. */
export interface RunnerOptions {
  /** Notify clients after local history removal commits. */
  onHistoryRemoved?: (ids: string[]) => void;
  /** Publish committed transitions to the runtime subscribers. */
  events: EventBus;
  /** Artificial pacing between events for UI (ms). 0 in tests. */
  eventDelayMs?: number;
  /** Optional explicit switch for LLM rolling semantic compaction (default: off unless env/run enables). */
  enableLlmCompaction?: boolean;
}

/** Stops an obsolete execution from publishing more events. */
export class RunPausedError extends Error {}

/** A command guard failed before this request could produce side effects. */
export class InvalidRunCommand extends Error {}

/** Per-runner execution handles. Persisted run state remains in runStore. */
export class RunnerContext {
  readonly imageCalls = new WeakMap<AgentMessage, string>();
  readonly managementTurns = new WeakMap<RunState, ManagementTurn>();
  readonly approved = new WeakSet<ToolCallRequest>();
  private readonly eventDelayMs: number;
  private readonly runAborts = new Map<string, AbortController>();
  readonly turnRoutes = new WeakMap<RunState, RouteResult>();

  constructor(readonly options: RunnerOptions) {
    this.eventDelayMs = options.eventDelayMs ?? 0;
  }

  /** Reuse the execution across approval decisions. Resuming a paused run gets a fresh signal. */
  acquireSignal(runId: string): AbortSignal {
    let controller = this.runAborts.get(runId);
    if (!controller) {
      controller = new AbortController();
      this.runAborts.set(runId, controller);
    }
    return controller.signal;
  }

  /** Capture the signal for cleanup even when a pause has already detached the controller. */
  currentSignal(runId: string): AbortSignal | undefined {
    return this.runAborts.get(runId)?.signal;
  }

  /** Require an active execution without restarting a paused or cancelled run. */
  signalFor(runId: string): AbortSignal {
    const signal = this.currentSignal(runId);
    if (!signal) throw new RunPausedError();
    return signal;
  }

  /** Stop pending work synchronously and detach its controller before a future resume. */
  interrupt(runId: string): void {
    this.runAborts.get(runId)?.abort();
    this.release(runId);
  }

  /** Forget the controller after the run reaches a terminal state. */
  release(runId: string): void {
    this.runAborts.delete(runId);
  }

  /** Publish a transition only while this execution still owns the run. */
  async emit(
    state: RunState,
    type: ZoraEventType,
    payload: unknown,
    source: "agent" | "system" | "tool" | "model" = "agent",
    parentEventId?: string,
    transition?: EventTransition
  ): Promise<ZoraEvent> {
    if (runStore.get(state.id) !== state || (state.status === "cancelled" &&
        !["run.cancelled", "approval.resolved", "skill.completed"].includes(type))) throw new RunPausedError();
    const evt = await this.options.events.publish(type, payload, {
      runId: state.id,
      threadId: state.threadId,
      source,
      transition,
      traceId: state.traceId,
      parentEventId:
        type === "run.started" ? undefined : (parentEventId ?? state.rootEventId)
    });
    if (this.eventDelayMs > 0) {
      await new Promise((r) => setTimeout(r, this.eventDelayMs));
    }
    return evt;
  }
}
