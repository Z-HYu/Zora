import { withLocale } from "../../i18n/locale";
import { eventRepository, skillRepository, runRepository } from "../../database/repository";
import { cancelRun } from "./lifecycle";
import type { RunnerContext } from "./runner-context";
import { runStore } from "./store";

/** Restores paused turns and outstanding approvals before accepting commands. */
export function recoverInterruptedRuns(runtime: RunnerContext): void {
  for (const row of runRepository.getActiveRuns()) {
    if (runStore.get(row.id)) continue;
    eventRepository.recoverFrames(row.id);
    const state = runStore.hydrateFromDb(row.id)!;
    const user = state.messages.findLast(m => m.runId === row.id && m.role === "user");
    const skill = skillRepository.getActiveForRun(row.id);
    // Skill pins and in-flight tool side effects cannot be resumed after exit.
    if (user && state.rootEventId && !skill && !user.directImage &&
        (state.status === "paused" || (state.status === "waiting_for_approval" && state.pendingToolCall))) {
      runtime.acquireSignal(row.id);
      if (state.approvedToolCall) runtime.approved.add(state.approvedToolCall);
      continue;
    }
    if (skill) skillRepository.completeSkillActivation(skill.id, "cancelled");
    void withLocale(state.locale, () => cancelRun(runtime, row.id, "interrupted"));
    runStore.delete(row.id);
  }
}
