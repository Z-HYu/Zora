import { t, withLocale } from "../../i18n/locale";
import { skillRepository } from "../../database/repository";
import { modelRouter } from "../../models/router";
import { SkillError } from "../../skills/pack";
import { skillRegistry } from "../../skills/registry";
import { SELF_MANAGEMENT } from "../../skills/selfManagementIntent";
import { estimateTokens } from "../context/compactor";
import { cancelRun, failRun } from "../run/lifecycle";
import type { RunnerContext } from "../run/runner-context";
import type { RunState } from "../run/state";
import { runStore } from "../run/store";
import type { RouteResult } from "./task-router";

/** Pin the explicit or routed skill for this turn, stopping execution if activation fails. */
export async function bootstrapSkill(
  runtime: RunnerContext,
  state: RunState,
  route: RouteResult,
  signal: AbortSignal
): Promise<boolean> {
  const selection = state.skillSelection ?? { mode: "auto" };
  if (route.localReply || selection.mode === "off" || state.skillActivationId) return true;
  const id = selection.mode === "explicit" ? selection.id : route.skillId;
  if (!id) return true;
  if (selection.mode === "auto") {
    const proposed = skillRegistry.getSkill(id);
    if (!proposed?.enabled || !proposed.auto || proposed.issue ||
        (id === SELF_MANAGEMENT && proposed.source !== "builtin")) {
      route.toolNames = [];
      route.localReply = t("agent.skillChanged");
      return true;
    }
  }
  const reason = selection.mode === "explicit" ? t("agent.manual")
    : route.source === "model" ? t("agent.matched") : t("agent.command");
  const activationId = crypto.randomUUID();
  const base = { skill_id: id, activation_id: activationId, selection: selection.mode,
    reason, match_score: 100 };
  await runtime.emit(state, "skill.matched", base, "system");
  if (signal.aborted || state.status !== "running") return false;
  try {
    const pack = skillRegistry.load(id);
    const window = state.contextWindow ?? modelRouter.getContextWindow(state.modelId);
    if (estimateTokens(pack.instructions) > window / 2) throw new SkillError("TOO_LARGE", t("agent.skillLong"));
    const details = { ...base, skill_name: pack.metadata.name, version: pack.metadata.version, digest: pack.digest };
    await runtime.emit(state, "skill.loaded", details, "system");
    if (signal.aborted || state.status !== "running") return false;
    if (!skillRegistry.valid(pack)) throw new SkillError("STALE",t("agent.skillStale"));
    await runtime.emit(state, "skill.activated", details, "system", state.rootEventId, {
      persist: () => skillRepository.addSkillActivation(activationId, id, state.id, base.match_score, reason,
        { traceId: state.traceId, digest: pack.digest, version: pack.metadata.version, selection: selection.mode }),
      apply: () => {
        runStore.update(state.id, { activeSkillId: id, skillActivationId: activationId, skill: pack });
        skillRegistry.pin(pack, () => {
          if (state.skillActivationId !== activationId) return;
          void withLocale(state.locale, () => cancelRun(runtime, state.id, t("agent.skillCancelled")));
        });
      }
    });
    return true;
  } catch (e) {
    const error = e instanceof SkillError ? e.message : t("agent.skillLoad");
    await runtime.emit(state, "skill.validation_failed", { ...base, error }, "system");
    await failRun(runtime, state.id, error);
    return false;
  }
}
