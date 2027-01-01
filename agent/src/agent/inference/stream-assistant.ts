import { t } from '../../i18n/locale';
import { logger } from '../../host/logger';
import { modelParameterTrace } from '../../models/parameterTrace';
import { permitsTool, type InferencePolicy } from '../../models/policy';
import type { ModelBackend } from '../../models/types';
import type { ModelContext } from '../context/context-builder';
import { failRun } from '../run/lifecycle';
import { type RunnerContext, RunPausedError } from '../run/runner-context';
import { checkToolBatchBudget } from '../loop/budgets';
import { runStore } from '../run/store';
import { finishAssistant } from './assistant-message';
import { collectModelResult } from './output-parser';

const STREAM_TIMEOUT_MS = 120_000;

/** 流式处理一次模型调用。恢复未完成的回复时沿用原消息，避免重复发布开始事件。 */
export async function streamAssistant(
  runtime: RunnerContext,
  runId: string,
  context: ModelContext,
  policy: InferencePolicy,
  backend: ModelBackend,
  openReply?: {
    /** 尚未结束的助手消息 ID，后续增量继续写入这条消息。 */
    id: string;
    /** 中断前已发布的可见正文，作为续写前缀参与解析。 */
    text: string;
  },
): Promise<
  | {
    /** 助手已完成回复，调用方可以结束本轮运行。 */
    kind: 'final';
    /** 从消息事件还原的完整可见正文，包含续写前的内容。 */
    text: string;
  }
  | {
    /** 助手请求调用工具，下一步由执行循环处理。 */
    kind: 'tool_call';
    /** 整批已随助手消息入队，执行前仍须逐项检查权限和审批。 */
    assistantMessageId: string;
  }
  | {
    /** 推理出错，已进入运行失败处理流程。 */
    kind: 'failed';
  }
  | {
    /** 执行已中断或运行状态已被替换，调用方应停止推进本次循环。 */
    kind: 'paused';
  }
> {
  const state = runStore.require(runId);
  const signal = runtime.signalFor(runId);
  const interrupted = () => signal.aborted || runStore.get(runId) !== state || state.status !== 'running';
  if (interrupted()) return { kind: 'paused' };
  const assistantMsgId = openReply?.id ?? crypto.randomUUID();
  const reasoningMsgId = crypto.randomUUID();
  const modelStart = Date.now();
  let firstTokenAt: number | undefined;
  const modelStartEvt = await runtime.emit(
    state,
    'model.started',
    {
      model_id: backend.id,
      model_name: backend.name,
      step: state.counters.steps,
    },
    'model',
  );
  if (interrupted()) return { kind: 'paused' };
  const modelSpanId = modelStartEvt.event_id;
  let reasoningOpen = false;
  let reasoningObserved = false;
  let resolved: Record<string, unknown> = {};
  const parameters = () => modelParameterTrace(policy, resolved, reasoningObserved);
  // Emit reasoning.* only when the model actually streams reasoning content.
  const openReasoning = async () => {
    if (reasoningOpen) return;
    reasoningOpen = true;
    await runtime.emit(
      state,
      'reasoning.started',
      { message_id: reasoningMsgId },
      'agent',
      modelSpanId,
    );
    if (interrupted()) return;
    await runtime.emit(
      state,
      'reasoning.message.started',
      { message_id: reasoningMsgId, role: 'reasoning' },
      'agent',
      modelSpanId,
    );
  };
  const closeReasoning = async () => {
    if (!reasoningOpen) return;
    await runtime.emit(
      state,
      'reasoning.message.completed',
      { message_id: reasoningMsgId },
      'agent',
      modelSpanId,
    );
    if (interrupted()) return;
    await runtime.emit(
      state,
      'reasoning.completed',
      { message_id: reasoningMsgId },
      'agent',
      modelSpanId,
    );
    reasoningOpen = false;
  };

  if (!openReply) {
    await runtime.emit(
      state,
      'message.started',
      { message_id: assistantMsgId, role: 'assistant' },
      'agent',
      modelSpanId,
    );
  }

  try {
    if (interrupted()) return { kind: 'paused' };
    const { protocol, definitions } = context.toolCalling;
    const stream = backend.generateStream({
      model: backend.id,
      messages: context.messages,
      stream: true,
      signal,
      onParameters: (fields) => { resolved = fields; },
      policy,
      tools: definitions,
    });
    let timer: ReturnType<typeof setTimeout> | undefined;
    const result = await Promise.race([
      collectModelResult(stream, {
        runId,
        protocol,
        sourceModelId: backend.id,
        sourceModelKey: protocol === 'native' ? backend.toolHistoryKey : undefined,
        messageId: assistantMsgId,
        replyPrefix: openReply?.text,
        echoPrefix: context.echoPrefix,
        skillId: state.activeSkillId,
        onReasoningDelta: async (delta) => {
          reasoningObserved = true;
          if (interrupted()) throw new RunPausedError();
          firstTokenAt ??= Date.now();
          // Model produced thinking → show in UI as 思考中
          await openReasoning();
          if (interrupted()) throw new RunPausedError();
          await runtime.emit(
            state,
            'reasoning.message.delta',
            { message_id: reasoningMsgId, delta },
            'agent',
            modelSpanId,
          );
        },
        onDelta: async (messageId, delta) => {
          if (interrupted()) throw new RunPausedError();
          firstTokenAt ??= Date.now();
          await closeReasoning();
          if (interrupted()) throw new RunPausedError();
          await runtime.emit(
            state,
            'message.delta',
            { message_id: messageId, role: 'assistant', delta },
            'agent',
            modelSpanId,
          );
        },
      }),
      new Promise<never>((_, reject) => {
        timer = setTimeout(
          () => reject(new Error(t('model.streamTimeout', STREAM_TIMEOUT_MS / 1000))),
          STREAM_TIMEOUT_MS,
        );
      }),
    ]).finally(() => clearTimeout(timer));
    if (interrupted()) return { kind: 'paused' };
    await closeReasoning();

    if (interrupted()) {
      return { kind: 'paused' };
    }

    const modelDurationMs = Math.max(0, Date.now() - modelStart);
    const ttftMs =
      firstTokenAt !== undefined ? Math.max(0, firstTokenAt - modelStart) : undefined;

    const calls = result.type === 'tool_call' ? result.toolCalls : [];
    if (calls.some((call) => !permitsTool(policy, call.toolName))) {
      throw new Error(t('agent.denied'));
    }
    if (calls.length) checkToolBatchBudget(state, calls.length);
    if (result.type !== 'tool_call' && !(result.type === 'message_delta' ? result.delta : result.text).trim()) {
      await runtime.emit(
        state,
        'message.delta',
        { message_id: assistantMsgId, role: 'assistant', delta: t('agent.empty') },
        'agent',
        modelSpanId,
      );
    }
    if (interrupted()) return { kind: 'paused' };
    const text = await finishAssistant(runtime, state, assistantMsgId, modelSpanId, calls);
    if (interrupted()) return { kind: 'paused' };
    await runtime.emit(
      state,
      'model.completed',
      {
        model_id: backend.id,
        model_name: backend.name,
        duration_ms: modelDurationMs,
        ttft_ms: ttftMs,
        parameters: parameters(),
        outcome: result.type,
      },
      'model',
      modelSpanId,
    );
    return calls.length ? { kind: 'tool_call', assistantMessageId: assistantMsgId } : { kind: 'final', text };
  } catch (err: unknown) {
    if (err instanceof RunPausedError || interrupted()) {
      return { kind: 'paused' };
    }
    const message = err instanceof Error ? err.message : t('agent.modelFailed');
    logger.error('runner', `Model error run=${runId}`, { error: message });
    await closeReasoning();
    if (interrupted()) return { kind: 'paused' };
    await runtime.emit(
      state,
      'message.completed',
      {
        message_id: assistantMsgId,
        role: 'assistant',
      },
      'agent',
      modelSpanId,
    );
    await runtime.emit(
      state,
      'model.failed',
      {
        model_id: backend.id,
        model_name: backend.name,
        duration_ms: Math.max(0, Date.now() - modelStart),
        parameters: parameters(),
        error: message,
      },
      'model',
      modelSpanId,
    );
    await failRun(runtime, runId, t('agent.inference', message));
    return { kind: 'failed' };
  }
}
