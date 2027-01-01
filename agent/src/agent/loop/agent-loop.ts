import { t } from '../../i18n/locale';
import { buildInferencePolicy } from '../../models/policy';
import { modelRouter } from '../../models/router';
import { skillRegistry } from '../../skills/registry';
import { scopedRoute } from '../../skills/runtime';
import { assembleContextWithTelemetry } from '../context/context-assembly';
import { executeToolBatch } from '../execution/tool-batch';
import { requireModelAccess } from '../inference/model-access';
import { streamAssistant } from '../inference/stream-assistant';
import { completeRun, failRun } from '../run/lifecycle';
import type { RunnerContext } from '../run/runner-context';
import type { RunState } from '../run/state';
import { runStore } from '../run/store';
import { checkBudgets } from './budgets';
import { prepareTurn } from './prepare-turn';

/** 在批次调度和模型推理之间循环，直到回复完成、暂停、取消或失败。 */
export async function agentLoop(
  runtime: RunnerContext,
  state: RunState,
  onResumed?: () => void,
): Promise<void> {
  const turn = await prepareTurn(runtime, state, onResumed);
  if (!turn) return;
  const { running, signal, route } = turn;
  let { openReply } = turn;
  const runId = state.id;

  // 新回复和暂停恢复共用同一队列，完成全部工具结果后才进入下一次推理。
  while (running()) {
    const policy = buildInferencePolicy(scopedRoute(state, route), modelRouter.getCapability(state.modelId));
    if (state.pendingBatch) {
      await executeToolBatch(runtime, state, policy, signal);
      if (!running()) return;
      continue;
    }
    const budget = checkBudgets(state);
    if (!budget.ok) {
      await failRun(runtime, runId, budget.reason ?? t('agent.limit'));
      return;
    }

    runStore.incrementSteps(runId);

    const backend = requireModelAccess(state);
    if (state.skill && !skillRegistry.valid(state.skill)) {
      await failRun(runtime, runId, t('agent.skillInvalid'));
      return;
    }
    const context = await assembleContextWithTelemetry(runtime, state, policy, backend, signal, openReply?.text);
    if (!context || !running()) return;
    runStore.incrementModelCalls(runId);

    const modelResult = await streamAssistant(runtime, runId, context, policy, backend, openReply);
    // 本次回复已提交后，工具执行结束时会生成新的助手消息。
    openReply = undefined;
    if (modelResult.kind === 'failed' || !running()) return;
    if (modelResult.kind === 'paused') return;

    if (modelResult.kind === 'final') {
      await completeRun(runtime, runId, modelResult.text);
      return;
    }
  }
}
