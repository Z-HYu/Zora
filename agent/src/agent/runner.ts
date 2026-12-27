import { currentLocale, withLocale, t } from "../i18n/locale";
import { modelRouter } from "../models/router";
import { resolveApproval } from "./execution/approval";
import { agentLoop } from "./loop/agent-loop";
import { cancelRun, pauseRun, enterRunning, failRun } from "./run/lifecycle";
import { recoverInterruptedRuns } from "./run/recovery";
import { RunnerContext, type RunnerOptions, InvalidRunCommand } from "./run/runner-context";
import type { RunState } from "./run/state";
import { runStore, threadStore, type CreateRunInput } from "./run/store";

export { InvalidRunCommand, type RunnerOptions };

/** Accept run commands and coordinate execution through a shared runtime. */
export class AgentRunner {
  private readonly runtime: RunnerContext;

  constructor(options: RunnerOptions) {
    this.runtime = new RunnerContext(options);
  }

  /** Creates a new execution even when a previous turn belongs to this thread. */
  createRun(input: CreateRunInput): RunState {
    return runStore.create(input);
  }

  /** Restore resumable runs before accepting new commands. */
  recoverInterruptedRuns(): void {
    recoverInterruptedRuns(this.runtime);
  }

  /** Return the current in-memory run, if loaded. */
  getRun(runId: string): RunState | undefined {
    return runStore.get(runId);
  }

  /** Stop synchronously and resolve after publishing cancellation. */
  cancelRun(runId: string, reason?: string): Promise<RunState> {
    return withLocale(runStore.require(runId).locale, () => cancelRun(this.runtime, runId, reason));
  }

  /** Suspend model work after validating the run can be paused. */
  pauseRun(runId: string): Promise<RunState> {
    return pauseRun(this.runtime, runId);
  }

  /** Calls onResumed when the running transition commits, before the turn finishes. */
  async resumeRun(runId: string, onResumed?: () => void): Promise<RunState> {
    const state = runStore.require(runId);
    if (state.status !== "paused") {
      throw new InvalidRunCommand(t("host.cannotResume", state.status));
    }
    if (!state.rootEventId) {
      // The original loop is still publishing the user message.
      await enterRunning(this.runtime, state, undefined, onResumed);
    } else {
      await this.executeRun(runId, onResumed);
    }
    return state;
  }

  /** Select an available backend for subsequent model calls. */
  setRunModel(runId: string, modelId: string): RunState {
    if (!modelRouter.hasBackend(modelId)) {
      throw new InvalidRunCommand(t("host.modelMissing", modelId));
    }
    return runStore.setModelId(runId, modelId);
  }

  /** Cancels the active run before cascading deletion across every turn of this thread. */
  deleteThread(threadId: string): boolean {
    const thread = threadStore.get(threadId);
    if (!thread) return false;
    if (thread.activeRunId && runStore.get(thread.activeRunId)) this.cancelRun(thread.activeRunId);
    runStore.deleteThread(threadId);
    return threadStore.delete(threadId);
  }

  /** Starts a pending run once. Resume and approval decisions use the same execution. */
  async startRun(runId: string): Promise<void> {
    const state = runStore.require(runId);
    if (state.status === "cancelled") return;
    if (state.status !== "pending") throw new Error("RUN_ALREADY_STARTED");
    await this.executeRun(runId);
  }

  /** Notify the caller when the decision commits, before continuing the run. */
  resolveApproval(
    approvalId: string, decision: "approved" | "denied", onResolved?: () => void
  ): Promise<void> {
    const state = runStore.findByApprovalId(approvalId);
    return withLocale(state?.locale ?? currentLocale(), () =>
      resolveApproval(this.runtime, runId => this.executeRun(runId), approvalId, decision, onResolved));
  }

  private async executeRun(runId: string, onResumed?: () => void): Promise<void> {
    const state = runStore.require(runId);
    await withLocale(state.locale, async () => {
      try {
        await agentLoop(this.runtime, state, onResumed);
      } catch (error) {
        if (runStore.get(runId) !== state || state.status === "cancelled") return;
        await failRun(this.runtime, runId, error instanceof Error && error.message ? error.message : t("host.failure"));
      }
    });
  }
}
