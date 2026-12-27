import { buildInferencePolicy } from "../../models/policy";
import { modelRouter, validateEndpointPrivacy } from "../../models/router";
import { getKillAbortSignal, isKillSwitchEngaged } from "../../security";
import { checkBudgets } from "../loop/budgets";
import type { RunnerContext } from "../run/runner-context";
import type { RunState } from "../run/state";
import { runStore } from "../run/store";
import type { RoutingPlan } from "./hybrid-router";
import type { RouteResult } from "./task-router";

/** Refine the proposed route within the run budget, falling back on invalid model output. */
export async function classifyTaskWithModel(
  runtime: RunnerContext,
  state: RunState,
  plan: RoutingPlan,
  parentId: string
): Promise<RouteResult> {
  const { prompt, parse, fallback } = plan;
  const backend = modelRouter.getBackend(state.modelId);
  const lastUser = state.messages.findLast(m => m.role === "user")?.content;
  if (!prompt || !parse || !lastUser || backend.type === "mock" || isKillSwitchEngaged() ||
      !checkBudgets(state).ok || !modelRouter.validatePrivacyPolicy(backend, state.privacyMode) ||
      (state.privacyMode === "allow_lan" && (!("endpoint" in backend) ||
        !validateEndpointPrivacy(String(backend.endpoint), state.privacyMode).allowed))) return fallback;
  const policy = buildInferencePolicy("simple", modelRouter.getCapability(state.modelId));
  policy.thinking = "off";
  policy.promptSuppressThinking = true;
  const started = Date.now();
  const fields = { purpose: "routing", model_id: backend.id, model_name: backend.name };
  const runSignal = runtime.signalFor(state.id);
  const span = await runtime.emit(state, "model.started", fields, "model", parentId);
  if (runSignal.aborted || state.status !== "running") return fallback;
  const signal = AbortSignal.any([
    runSignal, getKillAbortSignal(),
    AbortSignal.timeout(Math.max(1, Math.min(12000, state.budgets.maxRuntimeMs - (started - state.counters.startedAt))))
  ]);
  runStore.incrementModelCalls(state.id);
  let parsed: RouteResult | null = null;
  try {
    const stream = backend.generateStream({
      model: backend.id, stream: true, policy, temperature: 0, signal,
      messages: [{ role: "system", content: prompt }, { role: "user", content: lastUser }]
    });
    let text = "";
    for await (const chunk of stream) {
      if (signal.aborted || chunk.error || chunk.toolCall) throw new Error("invalid classification");
      text += chunk.text ?? "";
      if (text.length > 2048) throw new Error("oversize classification");
    }
    if (!signal.aborted) parsed = parse(text);
  } catch {
    // Never log classifier input or output, or execute a partial tool call.
  }
  if (runSignal.aborted || state.status !== "running") return fallback;
  await runtime.emit(state, parsed ? "model.completed" : "model.failed",
    { ...fields, duration_ms: Date.now()-started, ...(parsed ? {} : {error:"路由解析失败，已回退"}) }, "model", span.event_id);
  return parsed ? { ...parsed, classifier: parsed.localReply ? "clarify" : "matched" }
    : { ...fallback, classifier: "failed" };
}
