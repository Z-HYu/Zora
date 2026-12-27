import { t } from "../i18n/locale";
import { skillRegistry } from "./registry";
import { z } from "zod";
import { skillId } from "./pack";

export const selectionSchema = z.discriminatedUnion("mode", [
  z.object({ mode: z.literal("auto") }).strict(),
  z.object({ mode: z.literal("off") }).strict(),
  z.object({ mode: z.literal("explicit"), id: skillId }).strict(),
]);
export type SkillSelection = z.infer<typeof selectionSchema>;
interface SkillMatch {
  skillId: string;
  score: number;
  reason: string;
}

/** Preview literal manifest triggers for local settings. Results never select a run's skill. */
export function previewSkillTriggers(input: string) {
  const text = input.trim().toLowerCase();
  const candidates: SkillMatch[] = [];
  const blocked: string[] = [];
  for (const skill of skillRegistry.getSkills()) {
    const m = skill.metadata;
    const trigger = m.triggers.map((t) => t.toLowerCase()).filter((t) => t && text.includes(t))
      .sort((a, b) => b.length - a.length)[0];
    if (!trigger) continue;
    const reason = skill.issue || (!skill.enabled ? t("skill.disabled") : !skill.auto ? t("skill.manual") : "");
    if (reason) {
      blocked.push(m.name + " · " + reason);
      continue;
    }
    candidates.push({
      skillId: m.id,
      score: text === trigger ? 1 : .5 + .4 * trigger.length / text.length,
      reason: t("skill.trigger", trigger),
    });
  }
  candidates.sort((a, b) => b.score - a.score || a.skillId.localeCompare(b.skillId));
  const best = candidates.filter((item) => item.score === candidates[0]?.score);
  return { match: best.length === 1 ? best[0]! : null, candidates: best, blocked };
}
