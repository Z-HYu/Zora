export const SELF_MANAGEMENT = "zora-self-management";
export const STATUS = "zora.status";
export const PREVIEW = "zora.history.preview";
export const DELETE = "zora.history.delete";
export const managementTools = new Set([STATUS, PREVIEW, DELETE]);
export const managementHelp =
  "Zora 自管理可以查看运行状态，按最后更新时间统计或清理已结束及重启前中断的对话。可以先说“统计 1 个月前的历史对话”，再说“清理 1 个月前的历史对话”。永久删除前需要在本机桌面确认。";

export function asksAboutHistory(input: string) {
  const text = input.trim().replace(/\s+/g, "");
  const command = text
    .replace(
      /^(?:请问[，,]?)?(?:(?:你|zora)?(?:现在|目前)?(?:能否|能|可以|会|是否支持|支持)|怎么|如何|怎样)/i,
      "",
    )
    .replace(/(?:吗|么|呢)?[?？。]*$/, "");
  if (command === text || managementRequest(text)) return false;
  const request = managementRequest(command.replace(/^管理/, "查看"));
  return request !== undefined && request.action !== "status";
}

export type ManagementRequest =
  | { action: "status" | "clarify" }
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

// Only a complete, direct request can define a deletion scope. No model-supplied cutoffs or IDs.
export function managementRequest(input: string): ManagementRequest | undefined {
  const text = input.trim().replace(/\s+/g, "").replace(/[。！!]+$/, "")
    .replace(/^(?:请你?|麻烦你?)?(?:帮我|给我)?/, "");
  if (
    /^(?:(?:查看|显示|检查|查询|获取|看看)?(?:zora|你的|自身的?)(?:的)?(?:运行)?状态|(?:zora)?自检|查看运行状态)$/i
      .test(text)
  ) {
    return { action: "status" };
  }
  const match =
    /^(清理|清除|删除|清空|查看|查询|统计|预览|列出|看看|检查)(?:一下)?(?:zora的?|我的)?(.*?)(历史对话|历史会话|历史聊天|聊天记录|对话记录|会话记录|聊天历史|对话历史|会话历史|对话|会话)(?:的?数量)?$/i
      .exec(text);
  if (!match) return undefined;
  const range = parseRelativeRange(match[2]!);
  if (!range || /\d\s+\d/.test(input)) return { action: "clarify" };
  const remove = /^(清理|清除|删除|清空)$/.test(match[1]!) && !text.endsWith("数量");
  return { action: remove ? "delete" : "preview", ...range };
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
