import { t } from "../../i18n/locale";
import type { RunState } from "../run/state";

/** 执行下一步前的预算检查结果，检查本身不消耗额度。 */
export interface BudgetResult {
  /** 所有适用的计数和耗时均低于上限时为真。 */
  ok: boolean;
  /** 达到上限时，说明首个触发限制的预算项及其上限。 */
  reason?: string;
}

/** 依次检查步数、工具调用次数、模型调用次数和运行时长。无需模型时跳过模型额度检查。 */
export function checkBudgets(state: RunState, needsModel = true): BudgetResult {
  const { budgets, counters } = state;

  if (counters.steps >= budgets.maxSteps) {
    return { ok: false, reason: t("agent.budget", t("agent.steps"), budgets.maxSteps) };
  }
  if (counters.toolCalls >= budgets.maxToolCalls) {
    return { ok: false, reason: t("agent.budget", t("agent.toolCalls"), budgets.maxToolCalls) };
  }
  if (needsModel && counters.modelCalls >= budgets.maxModelCalls) {
    return { ok: false, reason: t("agent.budget", t("agent.modelCalls"), budgets.maxModelCalls) };
  }
  const elapsed = Date.now() - counters.startedAt;
  if (elapsed >= budgets.maxRuntimeMs) {
    return { ok: false, reason: t("agent.budget", t("agent.runtime"), budgets.maxRuntimeMs) };
  }
  return { ok: true };
}
