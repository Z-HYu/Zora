import { t } from '../../i18n/locale';
import { permitsTool, type InferencePolicy } from '../../models/policy';
import { capabilityResolver } from '../context/prompt/capability-resolver';
import type { RunnerContext } from '../run/runner-context';
import type { RunState, ToolCallRequest } from '../run/state';
import { runStore } from '../run/store';
import { executeToolAndRecord, prepareToolCall } from './tool-call';
import { nextToolGroup } from './tool-scheduler';

/** 处理当前助手消息的全部待执行调用。审批、暂停或取消时停止，恢复后从剩余队列继续。 */
export async function executeToolBatch(
  runtime: RunnerContext,
  state: RunState,
  policy: InferencePolicy,
  signal: AbortSignal,
): Promise<void> {
  const running = () => !signal.aborted && state.status === 'running' && runStore.get(state.id) === state;
  while (running() && state.pendingBatch) {
    const { assistantMessageId, calls } = state.pendingBatch;
    if (Date.now() - state.counters.startedAt >= state.budgets.maxRuntimeMs) {
      throw new Error(t('agent.budget', t('agent.runtime'), state.budgets.maxRuntimeMs));
    }
    const available = new Set(capabilityResolver.resolve(state).eligibleTools.map((tool) => tool.name));
    const ready: ToolCallRequest[] = [];
    // 参数流必须连续发布，避免多个工具的参数帧在同一条助手消息中交错。
    for (const call of nextToolGroup(state, calls)) {
      const advertised = permitsTool(policy, call.toolName) && available.has(call.toolName);
      const result = await prepareToolCall(runtime, call, { messageId: assistantMessageId, advertised, queued: true });
      if (!running() || result === 'suspended') return;
      if (result === 'ready') ready.push(call);
    }
    // 普通工具失败已转成独立结果。存储等基础设施异常要等同组任务结束后再上抛。
    const outcomes = await Promise.allSettled(ready.map((call) => executeToolAndRecord(runtime, state.id, call)));
    if (!running()) return;
    for (const result of outcomes) {
      if (result.status === 'rejected') throw result.reason;
    }
  }
}
