import { skillRepository } from "../../database/repository";
import { modelRouter } from "../../models/router";
import { skillMatcher } from "../../skills/matcher";
import { SkillError } from "../../skills/pack";
import { skillRegistry } from "../../skills/registry";
import { SELF_MANAGEMENT } from "../../skills/selfManagementIntent";
import { estimateTokens } from "../context/compactor";
import { cancelRun, failRun } from "../run/lifecycle";
import type { RunnerContext } from "../run/runner-context";
import type { RunState } from "../run/state";
import { runStore } from "../run/store";
import type { RouteResult } from "./task-router";

/** Match and pin a skill for this turn, stopping execution if activation fails. */
export async function bootstrapSkill(
  runtime: RunnerContext,
  state: RunState,
  route: RouteResult,
  signal: AbortSignal
): Promise<boolean> {
  const selection = state.skillSelection ?? { mode: "auto" };
  if (route.localReply || selection.mode === "off" || state.skillActivationId) return true;
  const text = state.messages.findLast(m => m.role === "user")?.content ?? "";
  const preview = skillMatcher.preview(text, route.intent);
  const proposed = route.skillId && selection.mode === "auto" ? skillRegistry.getSkill(route.skillId) : undefined;
  if (route.skillId && selection.mode === "auto" &&
      (!proposed?.enabled || !proposed.auto || proposed.issue ||
        (route.skillId === SELF_MANAGEMENT && proposed.source !== "builtin"))) {
    route.toolNames = [];
    route.localReply = "匹配的技能已停用或发生变化，请重新选择。";
    return true;
  }
  const match = selection.mode === "explicit"
    ? { skillId: selection.id, reason: "手动选择", score: 1 }
    : proposed ? { skillId: proposed.metadata.id, reason: "模型语义匹配", score: 1 } : preview.match;
  if (!match) {
    if (preview.candidates.length) {
      await runtime.emit(state, "skill.matched", {
        candidates: preview.candidates.map(c => c.skillId), reason: "多个技能匹配，请手动选择"
      }, "system");
      // An ambiguous match must not fall through into an unrestricted action.
      route.toolNames = [];
    }
    return true;
  }
  const id = match.skillId;
  const activationId = crypto.randomUUID();
  const base = { skill_id: id, activation_id: activationId, selection: selection.mode,
    reason: match.reason, match_score: Math.round(match.score * 100) };
  await runtime.emit(state, "skill.matched", base, "system");
  if (signal.aborted || state.status !== "running") return false;
  try {
    const pack = skillRegistry.load(id);
    const window = state.contextWindow ?? modelRouter.getContextWindow(state.modelId);
    if (estimateTokens(pack.instructions) > window / 2) throw new SkillError("TOO_LARGE", "技能正文过长，请精简后重试");
    const details = { ...base, skill_name: pack.metadata.name, version: pack.metadata.version, digest: pack.digest };
    await runtime.emit(state, "skill.loaded", details, "system");
    if (signal.aborted || state.status !== "running") return false;
    if (!skillRegistry.valid(pack)) throw new SkillError("STALE","技能已变化，请重试");
    await runtime.emit(state, "skill.activated", details, "system", state.rootEventId, {
      persist: () => skillRepository.addSkillActivation(activationId, id, state.id, base.match_score, match.reason,
        { traceId: state.traceId, digest: pack.digest, version: pack.metadata.version, selection: selection.mode }),
      apply: () => {
        runStore.update(state.id, { activeSkillId: id, skillActivationId: activationId, skill: pack });
        skillRegistry.pin(pack, () => {
          if (state.skillActivationId !== activationId) return;
          cancelRun(runtime, state.id, "技能已停用，已发生的操作不会自动撤销");
        });
      }
    });
    return true;
  } catch (e) {
    const error = e instanceof SkillError ? e.message : "技能加载失败，请检查文件并重新导入";
    await runtime.emit(state, "skill.validation_failed", { ...base, error }, "system");
    await failRun(runtime, state.id, error);
    return false;
  }
}
