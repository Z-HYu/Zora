import { skillRegistry, type LoadedSkill } from "./registry";

export interface SkillMatch {
  skillId: string;
  score: number; // 0.0 to 1.0
  reason: string;
}

export class SkillMatcher {
  /**
   * Matches user input against all enabled skills triggers.
   * Returns the best match above score threshold 0.5, or null if none.
   */
  public match(input: string): SkillMatch | null {
    const skills = skillRegistry.getSkills().filter(s => s.enabled);
    let bestMatch: SkillMatch | null = null;

    const cleanInput = input.trim().toLowerCase();
    if (cleanInput.length === 0) return null;

    for (const skill of skills) {
      let highestScore = 0;
      let matchedTrigger = "";

      const triggers = skill.metadata.triggers || [];
      for (const trigger of triggers) {
        const cleanTrigger = trigger.trim().toLowerCase();
        if (cleanTrigger.length === 0) continue;

        if (cleanInput === cleanTrigger) {
          highestScore = 1.0;
          matchedTrigger = trigger;
          break; // Perfect match
        } else if (cleanInput.includes(cleanTrigger)) {
          // Trigger is a substring of user input (e.g. "整理文件" in "帮我整理文件吧")
          // Calculate score based on ratio of trigger length to input length
          const score = 0.5 + 0.4 * (cleanTrigger.length / cleanInput.length);
          if (score > highestScore) {
            highestScore = score;
            matchedTrigger = trigger;
          }
        } else if (cleanTrigger.includes(cleanInput) && cleanInput.length >= 2) {
          // User input is a substring of trigger (e.g. "整理" in "整理文件")
          const score = 0.4 + 0.3 * (cleanInput.length / cleanTrigger.length);
          if (score > highestScore) {
            highestScore = score;
            matchedTrigger = trigger;
          }
        }
      }

      // We only consider matches with a score above 0.5
      if (highestScore >= 0.5) {
        if (!bestMatch || highestScore > bestMatch.score) {
          bestMatch = {
            skillId: skill.metadata.id,
            score: highestScore,
            reason: `匹配到触发词: "${matchedTrigger}"`
          };
        }
      }
    }

    return bestMatch;
  }
}

export const skillMatcher = new SkillMatcher();
