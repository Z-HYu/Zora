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

/** 接收任务命令，协调同一运行器内的执行、暂停、审批和恢复。 */
export class AgentRunner {
  /** 负责本运行器的事件发布和执行中断，跨轮次复用。 */
  private readonly runtime: RunnerContext;

  /** 使用调用方提供的事件总线和选项创建运行器，恢复历史任务需另行调用 `recoverInterruptedRuns`。 */
  constructor(options: RunnerOptions) {
    this.runtime = new RunnerContext(options);
  }

  /** 在新会话或空闲会话中创建 `pending` 任务。启动执行需另行调用 `startRun`。 */
  createRun(input: CreateRunInput): RunState {
    return runStore.create(input);
  }

  /** 在接收命令前加载可恢复的暂停和待审批任务，取消其余因进程退出而中断的任务。 */
  recoverInterruptedRuns(): void {
    recoverInterruptedRuns(this.runtime);
  }

  /** 返回任务的实时状态对象，未加载到内存时返回 `undefined`。 */
  getRun(runId: string): RunState | undefined {
    return runStore.get(runId);
  }

  /** 同步发出中断信号，在 `run.cancelled` 发布后返回状态。已结束的任务直接返回原状态。 */
  cancelRun(runId: string, reason?: string): Promise<RunState> {
    return withLocale(runStore.require(runId).locale, () => cancelRun(this.runtime, runId, reason));
  }

  /** 仅允许在任务处于 `running` 且没有工具正在执行时暂停，否则抛出 `InvalidRunCommand`。发布暂停事件后返回状态。 */
  pauseRun(runId: string): Promise<RunState> {
    return pauseRun(this.runtime, runId);
  }

  /**
   * 恢复处于 `paused` 的任务，其他状态会触发 `InvalidRunCommand`。
   * 恢复为 `running` 的变更提交后即调用 `onResumed`。若用户消息仍在发布，由原循环继续执行。
   */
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

  /** 为后续调用保存模型选择。模型后端不存在时抛出 `InvalidRunCommand`。 */
  setRunModel(runId: string, modelId: string): RunState {
    if (!modelRouter.hasBackend(modelId)) {
      throw new InvalidRunCommand(t("host.modelMissing", modelId));
    }
    return runStore.setModelId(runId, modelId);
  }

  /** 先对已加载的活跃任务发起取消，再清除会话的内存状态并级联删除历史。会话不存在时返回 `false`。 */
  deleteThread(threadId: string): boolean {
    const thread = threadStore.get(threadId);
    if (!thread) return false;
    if (thread.activeRunId && runStore.get(thread.activeRunId)) this.cancelRun(thread.activeRunId);
    runStore.deleteThread(threadId);
    return threadStore.delete(threadId);
  }

  /**
   * 启动 `pending` 任务。已取消的任务直接返回，其他非待启动状态会触发 `RUN_ALREADY_STARTED`。
   * 执行循环在暂停、等待审批或任务结束时均可返回，最终结果以任务状态为准。
   */
  async startRun(runId: string): Promise<void> {
    const state = runStore.require(runId);
    if (state.status === "cancelled") return;
    if (state.status !== "pending") throw new Error("RUN_ALREADY_STARTED");
    await this.executeRun(runId);
  }

  /**
   * 提交审批决定，缺失或已处理的审批会触发 `InvalidRunCommand`。
   * 决定提交后、继续执行前调用 `onResolved`，该回调不表示工具已执行。
   */
  resolveApproval(
    approvalId: string, decision: "approved" | "denied", onResolved?: () => void
  ): Promise<void> {
    const state = runStore.findByApprovalId(approvalId);
    return withLocale(state?.locale ?? currentLocale(), () =>
      resolveApproval(this.runtime, runId => this.executeRun(runId), approvalId, decision, onResolved));
  }

  /** 在本轮语言环境下执行循环。仅在状态对象仍有效且任务未取消时将异常记为任务失败。 */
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
