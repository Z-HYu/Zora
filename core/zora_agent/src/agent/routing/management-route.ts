import { t } from "../../i18n/locale";
import { z } from "zod";
import { skillRegistry } from "../../skills/registry";
import {
  DELETE,
  type ManagementRequest,
  parseRelativeRange,
  PREVIEW,
  SELF_MANAGEMENT,
  STATUS,
} from "../../skills/selfManagementIntent";
import type { RunState } from "../run/state";
import type { RouteResult } from "./task-router";

const range = z.string().min(1).max(48);
const skillId = z.literal(SELF_MANAGEMENT);
const proposal = z.discriminatedUnion("action", [
  z.object({ skillId, action: z.literal("help") }).strict(),
  z.object({ skillId, action: z.literal("status") }).strict(),
  z.object({ skillId, action: z.literal("clarify") }).strict(),
  z.object({ skillId, action: z.literal("preview"), range }).strict(),
  z
    .object({
      skillId,
      action: z.literal("delete"),
      scope: z.enum(["all_before", "retain_recent"]),
      range,
    })
    .strict(),
]);

/** Limit management to a single local text request and the enabled built-in skill. */
export function canManage(state: RunState): boolean {
  const selection = state.skillSelection;
  if (
    state.remote ||
    state.browser ||
    state.input.length !== 1 ||
    state.input[0]?.type !== "text" ||
    selection?.mode === "off" ||
    (selection?.mode === "explicit" && selection.id !== SELF_MANAGEMENT)
  ) {
    return false;
  }
  const skill = skillRegistry.getSkill(SELF_MANAGEMENT);
  return (
    !!skill?.enabled &&
    !skill.issue &&
    skill.source === "builtin" &&
    (selection?.mode === "explicit" || skill.auto)
  );
}

/** Bind a verified request to the minimum local tool set before activating the skill. */
export function managementRoute(
  request: ManagementRequest,
  source: "model" | "explicit",
): RouteResult {
  if (request.action === "help" || request.action === "clarify") {
    const help = request.action === "help";
    return {
      source,
      complexity: "simple",
      intent: "information",
      toolNames: [],
      reason: help ? "history_help" : "history_clarify",
      localReply: help
        ? t("history.help")
        : t("history.scope") + "\n" + t("history.help"),
    };
  }
  return {
    source,
    intent: "execution",
    complexity: "complex",
    reason: "self_management",
    skillId: SELF_MANAGEMENT,
    management: request,
    thinking: "off",
    toolNames:
      request.action === "delete"
        ? [PREVIEW, DELETE]
        : request.action === "preview"
          ? [PREVIEW]
          : [STATUS],
  };
}

const englishNumbers = [
  "one",
  "two",
  "three",
  "four",
  "five",
  "six",
  "seven",
  "eight",
  "nine",
  "ten",
  "eleven",
  "twelve",
];
const englishUnits = {
  day: "天",
  week: "周",
  month: "月",
  year: "年",
} as const;

// Only the quoted time expression is parsed here. All calendar arithmetic stays local.
function groundedRange(
  input: string,
  quote: string,
  retain: boolean,
  now: Date,
) {
  const start = input.indexOf(quote);
  if (start < 0 || /\d\s+\d/.test(input)) return;
  // A suffix of a larger quantity (e.g. 二个月 in 十二个月) is never a complete quote.
  const prefix = input.slice(0, start);
  if (/[零一二三四五六七八九十两.．]\s*$/.test(prefix)) return;
  const rest = prefix + " " + input.slice(start + quote.length);
  if (
    /[0-9年月周日]|国庆|季度|星期|[一二三四五六七八九十两]\s*天|\b(?:days?|weeks?|months?|years?)\b/i.test(
      rest,
    )
  )
    return;
  const english =
    /^(older than|last|past)\s+([a-z]+|\d+)\s+(day|week|month|year)s?$/i.exec(
      quote.trim(),
    );
  if (english) {
    if (retain !== (english[1]!.toLowerCase() !== "older than")) return;
    const value = english[2]!.toLowerCase();
    const amount = Number(value) || englishNumbers.indexOf(value) + 1;
    if (amount < 1 || amount > 3650) return;
    return {
      amount,
      unit: englishUnits[
        english[3]!.toLowerCase() as keyof typeof englishUnits
      ],
    };
  }
  const time = quote.replace(/\s+/g, "");
  if (retain)
    return time.startsWith("最近")
      ? parseRelativeRange(time.slice(2) + "前")
      : undefined;
  if (/^上个?月(?:之|以)?前$/.test(time)) {
    return {
      before: new Date(now.getFullYear(), now.getMonth() - 1, 1).getTime(),
    };
  }
  const normalized = time
    .replace(/^(?:超过|早于)(.+?)(?:未更新|没动过)?$/, "$1前")
    .replace(/(?:未更新|没动过)$/, "前")
    .replace(/^半年/, "6个月");
  const relative = parseRelativeRange(normalized);
  if (relative) return relative;
  const date =
    /^(?:(\d{4})年|(今年|去年))?(?:国庆节?|(\d{1,2})月(\d{1,2})[日号])(?:之|以)?前$/.exec(
      time,
    );
  if (!date) return;
  const year = date[1]
    ? Number(date[1])
    : now.getFullYear() - (date[2] === "去年" ? 1 : 0);
  const month = Number(date[3] ?? 10);
  const day = Number(date[4] ?? 1);
  const cutoff = new Date(year, month - 1, day);
  if (
    cutoff.getFullYear() !== year ||
    cutoff.getMonth() !== month - 1 ||
    cutoff.getDate() !== day ||
    cutoff >= now
  )
    return;
  return { before: cutoff.getTime() };
}

/** Validate a model proposal without accepting computed timestamps, IDs or approvals. */
export function parseManagementProposal(
  text: string,
  value: unknown,
  now = new Date(),
): RouteResult | null {
  const parsed = proposal.safeParse(value);
  if (!parsed.success) return null;
  const data = parsed.data;
  if (!("range" in data))
    return managementRoute({ action: data.action }, "model");
  const time = groundedRange(
    text,
    data.range,
    data.action === "delete" && data.scope === "retain_recent",
    now,
  );
  return managementRoute(
    time ? { action: data.action, ...time } : { action: "clarify" },
    "model",
  );
}
