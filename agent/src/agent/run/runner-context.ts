import type { EventBus, EventTransition } from '../../events/bus';
import type { ZoraEvent, ZoraEventType } from '../../events/protocol';
import type { ManagementTurn } from '../../tools/selfManagement';
import type { RouteResult } from '../routing/task-router';
import type { AgentMessage, RunState, ToolCallRequest } from './state';
import { runStore } from './store';

/** 同一 `AgentRunner` 下所有任务共用的事件通道和执行选项。 */
export interface RunnerOptions {
  /** 本地自管理操作提交历史清理事务后，通知调用方实际删除的会话标识。 */
  onHistoryRemoved?: (ids: string[]) => void;
  /** 将事件和相关状态变更一起提交，再通知订阅者。 */
  events: EventBus;
  /** 发布事件后额外等待的毫秒数，用于调节界面更新节奏，默认为 0。 */
  eventDelayMs?: number;
  /** 是否允许模型生成滚动摘要。本轮设置优先，二者均省略时读取 `ZORA_LLM_COMPACTION`，默认关闭。 */
  enableLlmCompaction?: boolean;
}

/** 执行已中断或状态对象已失效时，用于阻止旧执行继续输出。 */
export class RunPausedError extends Error {}

/** 命令未通过前置条件检查，尚未对任务产生副作用。 */
export class InvalidRunCommand extends Error {}

/** 管理单个运行器的中断信号和临时执行信息。任务状态由共享的 `runStore` 管理。 */
export class RunnerContext {
  /** 以用户消息为键保存生图工具调用标识，避免恢复或审批后重复生图。 */
  readonly imageCalls = new WeakMap<AgentMessage, string>();
  /** 保存每轮自管理操作的进度，使审批后能沿用已预览的目标。 */
  readonly managementTurns = new WeakMap<RunState, ManagementTurn>();
  /** 按请求对象身份记录已获审批的工具调用，供分发前再次核验。 */
  readonly approved = new WeakSet<ToolCallRequest>();
  /** 每次事件发布完成后的等待时间，单位为毫秒。 */
  private readonly eventDelayMs: number;
  /** 按任务标识持有当前执行的中断控制器，等待审批期间保留。 */
  private readonly runAborts = new Map<string, AbortController>();
  /** 缓存本轮的路由结果，供暂停恢复和审批后继续执行时复用。 */
  readonly turnRoutes = new WeakMap<RunState, RouteResult>();

  /** 为运行器初始化独立的执行上下文，并确定事件发布后的等待时间。 */
  constructor(
    /** 本运行器所有任务共用的事件总线和执行选项。 */
    readonly options: RunnerOptions,
  ) {
    this.eventDelayMs = options.eventDelayMs ?? 0;
  }

  /** 获取或创建执行信号。审批前后复用同一信号，中断后再次获取会创建新信号。 */
  acquireSignal(runId: string): AbortSignal {
    let controller = this.runAborts.get(runId);
    if (!controller) {
      controller = new AbortController();
      this.runAborts.set(runId, controller);
    }
    return controller.signal;
  }

  /** 读取当前信号供清理逻辑检查，控制器尚未创建或已移除时返回 `undefined`。 */
  currentSignal(runId: string): AbortSignal | undefined {
    return this.runAborts.get(runId)?.signal;
  }

  /** 要求已有执行信号，缺失时抛出 `RunPausedError`，避免意外重启已中断的任务。 */
  signalFor(runId: string): AbortSignal {
    const signal = this.currentSignal(runId);
    if (!signal) throw new RunPausedError();
    return signal;
  }

  /** 同步发出中断信号并移除控制器，已持有旧信号的异步操作仍能检测到中断。 */
  interrupt(runId: string): void {
    this.runAborts.get(runId)?.abort();
    this.release(runId);
  }

  /** 释放控制器引用，不向执行中的操作发送中断信号。 */
  release(runId: string): void {
    this.runAborts.delete(runId);
  }

  /**
   * 将状态变更与事件一同提交，默认以本轮的 `run.started` 为父事件。
   * 状态对象失效时抛出 `RunPausedError`。已取消的任务仅允许发布 `run.cancelled`、`approval.resolved` 和 `skill.completed`。
   * 等待订阅者处理及配置的延迟后返回事件，订阅者失败不会回滚已提交的变更。
   */
  async emit(
    state: RunState,
    type: ZoraEventType,
    payload: unknown,
    source: 'agent' | 'system' | 'tool' | 'model' = 'agent',
    parentEventId?: string,
    transition?: EventTransition,
  ): Promise<ZoraEvent> {
    if (runStore.get(state.id) !== state || (state.status === 'cancelled' &&
      !['run.cancelled', 'approval.resolved', 'skill.completed'].includes(type))) throw new RunPausedError();
    const evt = await this.options.events.publish(type, payload, {
      runId: state.id,
      threadId: state.threadId,
      source,
      transition,
      traceId: state.traceId,
      parentEventId:
        type === 'run.started' ? undefined : (parentEventId ?? state.rootEventId),
    });
    if (this.eventDelayMs > 0) {
      await new Promise((r) => setTimeout(r, this.eventDelayMs));
    }
    return evt;
  }
}
