import { t } from "../../i18n/locale";
import { parseMockCommand } from "../../models/mock";
import { buildInferencePolicy } from "../../models/policy";
import { modelRouter } from "../../models/router";
import { getKillAbortSignal, isKillSwitchEngaged } from "../../security";
import { requireModelAccess } from "../inference/model-access";
import { checkBudgets } from "../loop/budgets";
import type { RunnerContext } from "../run/runner-context";
import type { RunState } from "../run/state";
import { runStore } from "../run/store";
import {
  clarification,
  explicitRoute,
  modelRoutingPlan,
  type RouteResult,
} from "./task-router";

/** Classify a fresh turn once, without giving the classifier tools, history or attachment contents. */
export async function classifyTask(
  runtime: RunnerContext,
  state: RunState,
  parentId: string,
): Promise<RouteResult> {
  const lastUser =
    state.messages.findLast((m) => m.role === "user" && m.runId === state.id)
      ?.content ?? "";
  const explicit = explicitRoute(state, lastUser);
  if (explicit) return explicit;
  const budget = checkBudgets(state);
  if (!budget.ok) throw new Error(budget.reason);
  if (isKillSwitchEngaged()) return clarification(t("agent.paused"));
  const backend = requireModelAccess(state);
  if (backend.type === "mock") {
    const command = parseMockCommand(lastUser);
    return command
      ? {
          source: "explicit",
          intent: "execution",
          complexity: "complex",
          reason: "mock_command",
          toolNames: [command.name],
        }
      : {
          source: "default",
          intent: "information",
          complexity: "simple",
          reason: "mock",
          toolNames: [],
        };
  }
  const fallback = clarification(t("agent.unrecognized"));
  const { prompt, parse } = modelRoutingPlan(state, lastUser);
  const policy = buildInferencePolicy(
    "simple",
    modelRouter.getCapability(state.modelId),
  );
  policy.thinking = "off";
  policy.promptSuppressThinking = true;
  const started = Date.now();
  const fields = {
    purpose: "routing",
    model_id: backend.id,
    model_name: backend.name,
  };
  const runSignal = runtime.signalFor(state.id);
  const span = await runtime.emit(
    state,
    "model.started",
    fields,
    "model",
    parentId,
  );
  if (runSignal.aborted || state.status !== "running") return fallback;
  const signal = AbortSignal.any([
    runSignal,
    getKillAbortSignal(),
    AbortSignal.timeout(
      Math.max(
        1,
        Math.min(
          12000,
          state.budgets.maxRuntimeMs - (started - state.counters.startedAt),
        ),
      ),
    ),
  ]);
  runStore.incrementModelCalls(state.id);
  let parsed: RouteResult | null = null;
  try {
    const stream = backend.generateStream({
      model: backend.id,
      stream: true,
      policy,
      temperature: 0,
      signal,
      messages: [
        { role: "system", content: prompt },
        { role: "user", content: lastUser },
      ],
    });
    let text = "";
    let complete = false;
    for await (const chunk of stream) {
      if (complete || signal.aborted || chunk.error || chunk.toolCall || chunk.toolCalls?.length)
        throw new Error("invalid classification");
      complete = chunk.done;
      text += chunk.text ?? "";
      if (text.length > 2048) throw new Error("oversize classification");
    }
    if (complete && !signal.aborted) parsed = parse(text);
  } catch {
    // Never log classifier input or output, or execute a partial tool call.
  }
  if (runSignal.aborted || state.status !== "running") return fallback;
  await runtime.emit(
    state,
    parsed ? "model.completed" : "model.failed",
    {
      ...fields,
      duration_ms: Date.now() - started,
      ...(parsed ? {} : { error: t("agent.routeInvalid") }),
    },
    "model",
    span.event_id,
  );
  if (!parsed) return { ...fallback, classifier: "failed" };
  const clarify = parsed.localReply && parsed.reason !== "history_help";
  return {
    ...parsed,
    source: "model",
    classifier: clarify ? "clarify" : "matched",
  };
}
