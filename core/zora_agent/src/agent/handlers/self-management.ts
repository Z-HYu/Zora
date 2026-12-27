import { scopedRoute } from "../../skills/runtime";
import { SELF_MANAGEMENT, managementHelp, managementRequest } from "../../skills/selfManagementIntent";
import { ManagementTurn } from "../../tools/selfManagement";
import { handleToolCall } from "../execution/tool-call";
import { checkBudgets } from "../loop/budgets";
import type { RouteResult } from "../routing/task-router";
import { failRun } from "../run/lifecycle";
import type { RunnerContext } from "../run/runner-context";
import type { RunState } from "../run/state";
import { runStore } from "../run/store";
import { localReply } from "./local-reply";

/** Process local history operations without exposing the cleanup plan to a model. */
export async function executeManagement(runtime: RunnerContext, state: RunState, route: RouteResult) {
  const request = route.management ?? managementRequest(state.messages.findLast(m => m.role === "user")?.content ?? "");
  if (!request || route.intent !== "execution" || route.reason !== "self_management") {
    await localReply(runtime, state, managementHelp);
    return;
  }
  const signal = runtime.signalFor(state.id);
  let session = runtime.managementTurns.get(state);
  if (!session) {
    session = new ManagementTurn(state, request, runtime.options.onHistoryRemoved);
    runtime.managementTurns.set(state, session);
  }
  while (!signal.aborted && state.status === "running" && state.activeSkillId === SELF_MANAGEMENT) {
    const step = session.next();
    if ("message" in step) {
      if (step.failed) await failRun(runtime, state.id, step.message);
      else await localReply(runtime, state, step.message);
      return;
    }
    const budget = checkBudgets(state, false);
    if (!budget.ok) {
      await failRun(runtime, state.id, budget.reason ?? "Budget exceeded");
      return;
    }
    runStore.incrementSteps(state.id);
    const allowed = scopedRoute(state, route).toolNames?.includes(step.call.toolName) === true;
    if (!await handleToolCall(runtime, state.id, step.call, allowed)) return;
  }
}
