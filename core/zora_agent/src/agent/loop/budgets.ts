import type { RunState } from "../run/state";

export interface BudgetResult {
  ok: boolean;
  reason?: string;
}

export function checkBudgets(state: RunState, needsModel = true): BudgetResult {
  const { budgets, counters } = state;

  if (counters.steps >= budgets.maxSteps) {
    return { ok: false, reason: `Budget exceeded: maxSteps (${budgets.maxSteps})` };
  }
  if (counters.toolCalls >= budgets.maxToolCalls) {
    return { ok: false, reason: `Budget exceeded: maxToolCalls (${budgets.maxToolCalls})` };
  }
  if (needsModel && counters.modelCalls >= budgets.maxModelCalls) {
    return { ok: false, reason: `Budget exceeded: maxModelCalls (${budgets.maxModelCalls})` };
  }
  const elapsed = Date.now() - counters.startedAt;
  if (elapsed >= budgets.maxRuntimeMs) {
    return { ok: false, reason: `Budget exceeded: maxRuntimeMs (${budgets.maxRuntimeMs})` };
  }
  return { ok: true };
}
