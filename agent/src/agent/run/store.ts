import { currentLocale, normalizeLocale, t, withLocale, type Locale } from '../../i18n/locale';
import { sqlite } from '../../database/db';
import {
  eventRepository,
  messageRepository,
  runRepository,
  threadRepository,
  threadSummaryRepository,
  toolCallRepository,
} from '../../database/repository';
import { normalizeCompactionSummary, sliceUncompactedMessages } from '../context/compactor';
import { extractAttachments } from '../utils/attachments';
import type { CreateRunInput } from './types';
import {
  DEFAULT_BUDGETS,
  createDefaultCounters,
  type AgentMessage,
  type Observation,
  type RunState,
  type RunStatus,
  type ToolCallRequest,
} from './state';

export { extractAttachments } from '../utils/attachments';
export type { CreateRunInput } from './types';

/** 读写 SQLite 中的会话元数据，分别为客户端提供历史分页、为模型提供摘要和后续消息。 */
export class ThreadStore {
  /** 按指定标识和标题新建空会话。重复或已删除的标识会被数据库拒绝。 */
  create = threadRepository.createThread;
  /** 查询会话及其活跃任务和最新一轮状态，找不到时返回 `null`。 */
  get = threadRepository.getThread;
  /** 按最近更新时间从新到旧列出会话。 */
  list = threadRepository.getThreads;
  /** 更新标题和会话时间，返回更新后的记录，会话不存在时返回 `null`。 */
  rename = threadRepository.renameThread;
  /** 级联删除会话历史并保留删除标记，返回是否删除成功。调用方负责先停止执行。 */
  delete = threadRepository.deleteThread;

  /**
   * 读取 `beforeId` 之前的一页消息，不含游标本身。省略游标时从最新一页开始。
   * 每页默认 50 条，按轮次升序返回，同轮按写入顺序排列。游标不存在或属于其他会话时抛出 `INVALID_MESSAGE_CURSOR`。
   */
  messages(threadId: string, beforeId?: string, limit = 50) {
    return messageRepository.pageForThread(threadId, limit, beforeId);
  }

  /** 返回最新滚动摘要和摘要边界之后的消息。找不到边界时保留全部消息。 */
  history(threadId: string) {
    const latest = threadSummaryRepository.getLatestSummary(threadId);
    const compactionSummary = normalizeCompactionSummary(latest?.summary);
    const messages = sliceUncompactedMessages(
      messageRepository.getMessagesForThread(threadId),
      compactionSummary,
    );
    return { messages, compactionSummary };
  }
}

export const threadStore = new ThreadStore();

/** 管理已加载的可变任务状态。会话历史由 SQLite 保存，内存中的变更需显式持久化。 */
export class RunStore {
  /** 按任务标识保存状态对象，执行器通过对象身份识别已被替换的任务。 */
  private readonly runs = new Map<string, RunState>();

  /**
   * 在事务中创建 `pending` 任务并加载会话历史，提交后替换该会话的旧内存状态。
   * 标识重复、会话忙或会话已删除时，分别以 `RUN_ALREADY_EXISTS`、`THREAD_BUSY` 或 `THREAD_DELETED` 拒绝创建。
   */
  create(input: CreateRunInput): RunState {
    const locale = input.locale ?? currentLocale();
    return withLocale(locale, () => this.createInLocale(input, locale));
  }

  /** 在本轮语言环境中生成附件默认名称和会话标题，并保存本轮的语言设置。 */
  private createInLocale(input: CreateRunInput, locale: Locale): RunState {
    const id = input.runId ?? crypto.randomUUID();
    const threadId = input.threadId ?? crypto.randomUUID();
    const text = input.input.find((p) => p.type === 'text')?.text ?? '';
    const attachments = extractAttachments(input.input);
    const title = text.trim() || attachments[0]?.name || '';
    const now = Date.now();
    const state = sqlite.transaction((): RunState => {
      if (runRepository.getRun(id)) throw new Error('RUN_ALREADY_EXISTS');
      const thread = threadStore.get(threadId);
      if (thread?.activeRunId) throw new Error('THREAD_BUSY');
      if (!thread) threadStore.create(threadId, title.length > 30 ? title.substring(0, 28) + '...' : title);

      const deviceId = input.deviceId ?? 'device_local';
      const modelId = input.modelId ?? thread?.modelId ?? undefined;
      const privacyMode = input.privacyMode ?? 'local_only';
      const runSeq = runRepository.createRun(
        id, threadId, deviceId, input.input, modelId, privacyMode, locale, input.budgets?.maxToolCalls,
      );
      const history = threadStore.history(threadId);
      if (input.input.length) {
        history.messages.push({
          id: crypto.randomUUID(),
          runId: id,
          threadId,
          role: 'user',
          content: text,
          ...(attachments.length > 0 ? { attachments } : {}),
          createdAt: now,
        });
      }
      return {
        id,
        threadId,
        runSeq,
        locale,
        userId: input.userId ?? 'user_local',
        deviceId,
        remote: input.remote === true,
        browser: input.browser,
        status: 'pending',
        input: input.input,
        ...history,
        observations: [],
        skillSelection: input.skillSelection,
        privacyMode,
        modelId,
        contextWindow: input.contextWindow,
        enableLlmCompaction: input.enableLlmCompaction,
        budgets: { ...DEFAULT_BUDGETS, ...input.budgets },
        counters: createDefaultCounters(now),
        createdAt: now,
        updatedAt: now,
      };
    }).immediate();
    this.deleteThread(threadId);
    this.runs.set(id, state);
    return state;
  }

  /** 返回内存中的状态对象，未加载时返回 `undefined`，不会自动查询数据库。 */
  get(runId: string): RunState | undefined {
    return this.runs.get(runId);
  }

  /** 获取已加载的状态对象，未加载时抛出包含任务标识的错误。 */
  require(runId: string): RunState {
    const state = this.runs.get(runId);
    if (!state) throw new Error(t('replay.runMissing', runId));
    return state;
  }

  /** 仅移除指定任务的内存状态，返回是否移除了记录。 */
  delete(runId: string): boolean {
    return this.runs.delete(runId);
  }

  /** 清除会话下所有任务的内存状态，取消执行和删除数据库记录由调用方负责。 */
  deleteThread(threadId: string): void {
    for (const run of this.runs.values()) {
      if (run.threadId === threadId) this.runs.delete(run.id);
    }
  }

  /** 就地更新内存状态和时间戳。从暂停或等待审批恢复时，将等待时间排除在执行预算之外。 */
  update(runId: string, patch: Partial<RunState>): RunState {
    const state = this.require(runId);
    const now = Date.now();
    if (patch.status === 'running' && (state.status === 'paused' || state.status === 'waiting_for_approval')) {
      // User wait time does not consume the execution budget.
      state.counters.startedAt += now - Math.max(state.updatedAt, state.counters.startedAt);
    }
    Object.assign(state, patch, { updatedAt: now });
    if (patch.status === 'completed' || patch.status === 'failed' || patch.status === 'cancelled') {
      // 终态不再向模型续写，同步清除内存中的原生回传数据。
      for (const message of state.messages) {
        if (message.nativeCall) delete message.nativeCall;
        for (const call of message.toolCalls ?? []) delete call.nativeCall;
      }
      state.pendingBatch = undefined;
      state.executingToolCallIds = undefined;
      if (state.pendingToolCall) delete state.pendingToolCall.nativeCall;
      if (state.approvedToolCall) delete state.approvedToolCall.nativeCall;
    }
    return state;
  }

  /** 先持久化任务状态，再更新内存。错误详情仅保留在内存中，此方法不发布事件。 */
  setStatus(runId: string, status: RunStatus, error?: string): RunState {
    this.require(runId);
    runRepository.updateRunStatus(runId, status);
    return this.update(runId, { status, error });
  }

  /** 同步更新数据库和内存中的模型选择，省略标识时清除本轮的指定模型。 */
  setModelId(runId: string, modelId?: string): RunState {
    const state = this.require(runId);
    runRepository.updateRunModel(runId, modelId);
    state.modelId = modelId;
    state.updatedAt = Date.now();
    return state;
  }

  /** 向内存历史追加消息副本，使用当前任务和会话的标识覆盖传入值。 */
  addMessage(runId: string, message: AgentMessage): void {
    const state = this.require(runId);
    state.messages.push({ ...message, runId, threadId: state.threadId });
    state.updatedAt = Date.now();
  }

  /** 将工具结果或审批反馈追加到本轮的内存观察记录，供后续步骤读取。 */
  addObservation(runId: string, observation: Observation): void {
    const state = this.require(runId);
    state.observations.push(observation);
    state.updatedAt = Date.now();
  }

  /** 记录一个执行步骤，直接生图和自管理步骤也计入预算。 */
  incrementSteps(runId: string): void {
    const state = this.require(runId);
    state.counters.steps += 1;
    state.updatedAt = Date.now();
  }

  /** 记录一次模型调用，路由分类、语义摘要和回复生成共用此预算。 */
  incrementModelCalls(runId: string): void {
    const state = this.require(runId);
    state.counters.modelCalls += 1;
    state.updatedAt = Date.now();
  }

  /** 在策略检查前计入一次工具请求，后续被拒绝的请求也消耗预算。 */
  incrementToolCalls(runId: string): void {
    const state = this.require(runId);
    state.counters.toolCalls += 1;
    state.updatedAt = Date.now();
  }

  /** 只移除已结束或已交给审批流程的调用，其他项仍按声明顺序等待调度。 */
  removePendingCall(runId: string, callId: string): void {
    const state = this.require(runId);
    const batch = state.pendingBatch;
    if (!batch) return;
    batch.calls = batch.calls.filter((call) => call.id !== callId);
    if (!batch.calls.length) state.pendingBatch = undefined;
  }

  /** 在审批请求提交后，将内存状态切换为等待审批并保留对应的工具调用。 */
  setWaitingForApproval(
    runId: string,
    approvalId: string,
    toolCall: ToolCallRequest,
  ): RunState {
    this.removePendingCall(runId, toolCall.id);
    return this.update(runId, {
      status: 'waiting_for_approval',
      pendingApprovalId: approvalId,
      pendingToolCall: toolCall,
    });
  }

  /**
   * 从数据库重建本轮状态、会话上下文和待处理的审批信息，覆盖同标识的内存状态。
   * 工具调用次数包含已进入队列的请求。任务不存在时返回 `null`，不会创建新一轮任务。
   */
  hydrateFromDb(runId: string): RunState | null {
    const row = runRepository.getRun(runId);
    if (!row) return null;
    const root = eventRepository.getRunStart(runId);
    const history = threadStore.history(row.threadId);
    // The staged assistant is visible to history readers. The runner supplies
    // it separately for continuation and appends it to model history on finish.
    if (row.status === 'paused' || row.status === 'running') {
      const open = eventRepository.getOpenAssistantReply(runId);
      if (open) history.messages = history.messages.filter((message) => message.id !== open.id);
    }
    const user = history.messages.findLast((m) => m.runId === runId && m.role === 'user');
    const status = row.status as RunStatus;
    const resumable = status === 'waiting_for_approval' || status === 'paused' || status === 'running';
    if (resumable) {
      toolCallRepository.restoreNativeCalls(runId, row.modelId, history.messages);
    }
    const approvedToolCall =
      status === 'paused' || status === 'running'
        ? (toolCallRepository.getApprovedPendingToolCallForRun(runId) ?? undefined)
        : undefined;
    const pendingApproval =
      status === 'waiting_for_approval'
        ? toolCallRepository.getPendingApprovalForRun(runId)
        : null;

    const state: RunState = {
      id: row.id,
      threadId: row.threadId,
      runSeq: row.runSeq,
      locale: normalizeLocale(row.locale),
      rootEventId: root?.event_id,
      traceId: root?.trace_id ?? undefined,
      userId: 'user_local',
      deviceId: row.deviceId,
      remote: user?.remote === true,
      skillSelection: user?.skillSelection,
      status,
      input: Array.isArray(row.input) ? row.input : [],
      ...history,
      observations: [],
      pendingApprovalId: pendingApproval?.approvalId,
      pendingToolCall: pendingApproval?.toolCall,
      pendingBatch: resumable ? toolCallRepository.getPendingBatch(runId) : undefined,
      approvedToolCall,
      privacyMode: row.privacyMode ?? 'local_only',
      modelId: row.modelId ?? undefined,
      budgets: { ...DEFAULT_BUDGETS, maxToolCalls: row.maxToolCalls ?? DEFAULT_BUDGETS.maxToolCalls },
      counters: { ...createDefaultCounters(), toolCalls: toolCallRepository.countForRun(runId) },
      createdAt: row.startedAt,
      updatedAt: row.updatedAt,
    };

    this.runs.set(runId, state);
    return state;
  }

  /** 按待处理的审批标识查找内存中的任务，未匹配时返回 `undefined`。 */
  findByApprovalId(approvalId: string): RunState | undefined {
    for (const run of this.runs.values()) {
      if (run.pendingApprovalId === approvalId) return run;
    }
    return undefined;
  }
}

export const runStore = new RunStore();
