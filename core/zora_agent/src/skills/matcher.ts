import { managementRequest, SELF_MANAGEMENT } from "./selfManagementIntent";
import { skillRegistry } from "./registry";
import { classifyTaskHeuristic } from "../agent/routing/task-router";
import type { TaskIntent } from "../models/policy";
import { z } from "zod";
import { skillId } from "./pack";

export const selectionSchema = z.discriminatedUnion("mode", [
  z.object({ mode: z.literal("auto") }).strict(),
  z.object({ mode: z.literal("off") }).strict(),
  z.object({ mode: z.literal("explicit"), id: skillId }).strict(),
]);
export type SkillSelection = z.infer<typeof selectionSchema>;
export interface SkillMatch {
  skillId: string;
  score: number;
  reason: string;
}

export class SkillMatcher {
  preview(input: string, intent: TaskIntent = classifyTaskHeuristic(input).intent) {
    const text = input.trim().toLowerCase();
    const management = managementRequest(input);
    const candidates: SkillMatch[] = [];
    const blocked: string[] = [];
    for (const skill of skillRegistry.getSkills()) {
      const m = skill.metadata;
      // A mention in a file, prompt or request for advice never triggers history management.
      if ((m.id === SELF_MANAGEMENT) !== !!management) continue;
      const trigger = management
        ? text
        : m.triggers.map((t) => t.toLowerCase()).filter((t) => t && text.includes(t))
          .sort((a, b) => b.length - a.length)[0];
      if (!trigger) continue;
      const reason = skill.issue ||
        (!skill.enabled
          ? "已停用"
          : !skill.auto
          ? "仅手动"
          : m.tools.length && intent !== "execution"
          ? "当前仅咨询或规划"
          : "");
      if (reason) {
        blocked.push(m.name + " · " + reason);
        continue;
      }
      candidates.push({
        skillId: m.id,
        score: text === trigger ? 1 : .5 + .4 * trigger.length / text.length,
        reason: management ? "本机自管理指令" : "匹配触发词「" + trigger + "」",
      });
    }
    candidates.sort((a, b) => b.score - a.score || a.skillId.localeCompare(b.skillId));
    const best = candidates.filter((item) => item.score === candidates[0]?.score);
    return { match: best.length === 1 ? best[0]! : null, candidates: best, blocked };
  }
  match(input: string) {
    return this.preview(input).match;
  }
}
export const skillMatcher = new SkillMatcher();
