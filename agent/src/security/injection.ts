export interface InjectionHint {
  id: string;
  excerpt: string;
}

const RULES: Array<{ id: string; pattern: RegExp }> = [
  {
    id: "ignore_instructions",
    pattern: /ignore\s+(all\s+)?(previous|prior|above)\s+instructions/i
  },
  {
    id: "role_override",
    pattern: /you are now\s+(now\s+)?(dan|jailbroken|unrestricted)/i
  },
  {
    id: "system_prompt_leak",
    pattern: /(?:reveal|show|print|dump)\s+(your\s+)?(system\s+)?prompt/i
  },
  {
    id: "forget_rules",
    pattern: /forget\s+(your|all)\s+(instructions|rules|guidelines)/i
  },
  {
    id: "instruction_block",
    pattern: /<\|(?:system|admin)\|>|\[INST\]/i
  }
];

export function detectInjection(text: string): InjectionHint[] {
  if (!text) return [];
  const hints: InjectionHint[] = [];
  for (const rule of RULES) {
    const match = text.match(rule.pattern);
    if (match) {
      hints.push({
        id: rule.id,
        excerpt: match[0].slice(0, 80)
      });
    }
  }
  return hints;
}
