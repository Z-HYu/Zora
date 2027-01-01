import { t } from '../../i18n/locale';
import type { RunState } from '../run/state';

/** 执行下一步前的预算检查结果，检查本身不消耗额度。 */
export interface BudgetResult {
  /** 所有适用的计数和耗时均低于上限时为真。 */
  ok: boolean;
  /** 达到上限时，说明首个触发限制的预算项及其上限。 */
  reason?: string;
}

/** 检查步数、运行时长及下一步所需的额度。本地动作检查工具额度，推理在确定批次大小后另行检查。 */
export function checkBudgets(state: RunState, needsModel = true): BudgetResult {
  const { budgets, counters } = state;

  if (counters.steps >= budgets.maxSteps) {
    return { ok: false, reason: t('agent.budget', t('agent.steps'), budgets.maxSteps) };
  }
  // 工具额度耗尽后仍需让模型读取最后一批结果并作答，后续调用在入队前校验。
  if (!needsModel && counters.toolCalls >= budgets.maxToolCalls) {
    return { ok: false, reason: t('agent.budget', t('agent.toolCalls'), budgets.maxToolCalls) };
  }
  if (needsModel && counters.modelCalls >= budgets.maxModelCalls) {
    return { ok: false, reason: t('agent.budget', t('agent.modelCalls'), budgets.maxModelCalls) };
  }
  const elapsed = Date.now() - counters.startedAt;
  if (elapsed >= budgets.maxRuntimeMs) {
    return { ok: false, reason: t('agent.budget', t('agent.runtime'), budgets.maxRuntimeMs) };
  }
  return { ok: true };
}

/** 按完整批次预留额度，超出时在调用任何一个工具之前拒绝整批请求。 */
export function checkToolBatchBudget(state: RunState, count: number): void {
  if (count > state.budgets.maxToolCalls - state.counters.toolCalls) {
    throw new Error(t('agent.budget', t('agent.toolCalls'), state.budgets.maxToolCalls));
  }
}
