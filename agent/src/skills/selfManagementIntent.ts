export const SELF_MANAGEMENT = "zora-self-management";
export const STATUS = "zora_status";
export const PREVIEW = "zora_history_preview";
export const DELETE = "zora_history_delete";
export const managementTools = new Set([STATUS, PREVIEW, DELETE]);

export type ManagementRequest =
  | { action: "status" | "clarify" | "help" }
  | { action: "preview" | "delete"; before: number }
  | { action: "preview" | "delete"; amount: number; unit: "天" | "周" | "月" | "年" };

const digits = "零一二三四五六七八九";
function quantity(value: string) {
  if (/^\d+$/.test(value)) return Number(value);
  const n = value.replace("两", "二");
  if (/^[一二三四五六七八九]?十[一二三四五六七八九]?$/.test(n)) {
    const [a, b] = n.split("十");
    return (a ? digits.indexOf(a) : 1) * 10 + (b ? digits.indexOf(b) : 0);
  }
  return n.length === 1 ? digits.indexOf(n) : -1;
}

const units = { day: "天", week: "周", month: "月", year: "年" } as const;

/** Parse the complete local command. Invalid reserved commands never fall through to inference. */
export function parseManagementCommand(input: string): ManagementRequest | undefined {
  const text = input.trim();
  if (text === "/status") return { action: "status" };
  if (text === "/history help" || text === "/history") return { action: "help" };
  if (!/^\/(?:history|status)(?:\s|$)/.test(text)) return;
  const match = /^\/history[ \t]+(preview|delete)[ \t]+([1-9]\d{0,3})[ \t]+(day|week|month|year)$/.exec(text);
  if (!match || Number(match[2]) > 3650) return { action: "clarify" };
  return {
    action: match[1] === "delete" ? "delete" : "preview",
    amount: Number(match[2]),
    unit: units[match[3] as keyof typeof units],
  };
}

export function parseRelativeRange(value: string) {
  const range = /^(\d+|[一二两三四五六七八九十]+)个?(天|周|星期|月|年)(?:以|之)?前的?$/.exec(value);
  if (!range) return undefined;
  const amount = quantity(range[1]!);
  if (!(amount >= 1 && amount <= 3650)) return undefined;
  const unit = range[2] === "星期" ? "周" : range[2] as "天" | "周" | "月" | "年";
  return { amount, unit } as const;
}

export function cutoffFor(now: Date, amount: number, unit: "天" | "周" | "月" | "年") {
  const result = new Date(now);
  if (unit === "月" || unit === "年") {
    const day = result.getDate();
    result.setDate(1);
    result.setMonth(result.getMonth() - amount * (unit === "年" ? 12 : 1));
    const last = new Date(result.getFullYear(), result.getMonth() + 1, 0).getDate();
    result.setDate(Math.min(day, last));
  } else result.setDate(result.getDate() - amount * (unit === "周" ? 7 : 1));
  result.setMilliseconds(0);
  return result;
}
