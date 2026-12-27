import { t } from "../../i18n/locale";
import type { RunState } from "../run/state";

export interface BudgetResult {
  ok: boolean;
  reason?: string;
}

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
