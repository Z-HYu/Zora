import { asksAboutHistory, managementRequest, STATUS, PREVIEW, DELETE } from "../../skills/selfManagementIntent";
import type { TaskIntent, TaskPlan } from "../../models/policy";

export interface RouteResult extends TaskPlan {
  source: "heuristic" | "model" | "default";
  reason: string;
  needsModelRoute?: boolean;
  skillId?: string;
  management?: import("../../skills/selfManagementIntent").ManagementRequest;
  localReply?: string;
  classifier?: "matched" | "clarify" | "failed";
}

const CAPABILITY_QUERY =
  /^(?:请问[，, ]*)?(?:(?:你(?:们)?|zora|当前(?:模型|助手|系统)|这个助手)(?:现在|目前|都|还)?(?:有(?:什么|哪些|没有)|会|能|可以|支持|具备|是否|用的是什么模型|是什么模型|用什么模型)|(?:是否)?支持.*(?:吗|么|[?？])|(?:can|could|do|are) you\b|what (?:can you|tools|capabilities|model)\b|does zora\b)/i;
const PLAN_ONLY =
  /^(?:请|帮我)?(?:如何|怎么|怎样|设计|规划|制定|给(?:我|出)|分析|比较|对比|评估).*(?:方案|架构|策略|设计|计划|利弊)|^(?:design|plan|compare|propose|how (?:would|should))\b/i;
const IMAGE_INTENT =
  /^(?:image\.generate\b|文生图|出图|(?:画|绘制|生成)(?:一[张幅个只]|几张)?.*?(?:图|海报|插画|封面|壁纸|头像|照片|猫|狗|风景|logo)|(?:draw|generate|create|paint|render)\b.*?\b(?:image|picture|photo|poster|illustration|logo|wallpaper|artwork|drawing|cat|dog)\b)/i;
const GREETING = /^(你好|您好|hi\b|hello\b|hey\b|谢谢|thank|再见|bye|你是谁|介绍一下|what are you|who are you|帮助|help\b)/i;
const MULTI_STEP = /然后|接着|再(?:把|将|执行|生成|写|读)|并(?:且|将|把|执行|生成|写|保存|整理|删除|分析)|\b(?:and then|then|and (?:run|write|read|save|generate))\b/i;

function singleTool(text: string): string | undefined {
  if (IMAGE_INTENT.test(text)) return "image.generate";
  if (/^(?:screenshot\b|screen\.capture\b|截(?:图|屏|一张屏)|捕获屏幕|take (?:a )?screenshot)/i.test(text)) return "screen.capture";
  if (/^(?:file\.read\b|read\b|cat\b|读取|打开文件|查看文件)/i.test(text)) return "file.read";
  if (/^(?:file\.write\b|write\b|写入|写文件)/i.test(text)) return "file.write";
  if (/^(?:shell\.run\b|run\b|exec\b|ls\b|执行命令|运行命令|列出.*目录|当前目录.*文件)/i.test(text)) return "shell.run";
  if (/^(?:memory\.search\b|搜索记忆|查找记忆)/i.test(text)) return "memory.search";
  if (/^(?:memory\.write\b|记住)/i.test(text)) return "memory.write";
  if (/^(?:memory\.delete\b|删除记忆|忘掉)/i.test(text)) return "memory.delete";
  return undefined;
}

export function classifyTaskHeuristic(
  userText: string,
  options?: { hasActiveSkill?: boolean; hasObservations?: boolean }
): RouteResult {
  const text = userText.trim();
  const command = text.replace(/^(?:请(?:你)?|帮我|给我|please\s+|麻烦你?)\s*/i, "")
    .replace(/^帮我\s*/, "");
  const simple = { complexity: "simple", source: "heuristic" } as const;
  const execute = { complexity: "complex", intent: "execution", source: "heuristic" } as const;
  if (!text) return { ...simple, intent: "conversation", reason: "empty_input" };

  // Asking about a capability or planning an action grants no permission to act.
  if (asksAboutHistory(text)) {
    return { ...simple, intent: CAPABILITY_QUERY.test(text) ? "capability_query" : "information", reason: "history_help" };
  }
  if ((CAPABILITY_QUERY.test(text) || /^(?:可以|能否|能|会|支持).*(?:吗|么|[?？])$/.test(command)) &&
      !/[?？。！]\s*\S/.test(text)) {
    return { ...simple, intent: "capability_query", reason: "capability_query" };
  }
  if (/只(?:给|要|需).*方案|不要执行|(?:不要|禁止|别)(?:再|帮我)?(?:整理|调用|移动|删除|操作|运行|写入)|仅讨论|do not execute|plan only/i.test(text) ||
      (PLAN_ONLY.test(text) && !MULTI_STEP.test(text))) {
    return { ...simple, complexity: "complex", intent: "planning", reason: "planning" };
  }
  if (/^(?:如何|怎么|怎样|为什么|什么是|解释|how (?:to|do i)|what is|explain\b)/i.test(command) ||
      (/^(?:生成|写|提供|create |generate |write ).*(?:提示词|\bprompt\b)/i.test(command) &&
        !MULTI_STEP.test(command))) {
    return { ...simple, intent: "information", reason: "explanation" };
  }

  const management = managementRequest(text);
  if (management) {
    const toolNames = management.action === "status" ? [STATUS] : management.action === "delete"
      ? [PREVIEW, DELETE] : management.action === "preview" ? [PREVIEW] : [];
    return { ...execute, reason: "self_management", toolNames, thinking: "off" };
  }
  const tool = singleTool(command);
  if (tool && !MULTI_STEP.test(command)) {
    const image = tool === "image.generate";
    // Keep the existing route labels for image and explicit CLI commands.
    const cli = /^(?:read|write|exec|run|shell\.run|file\.(?:read|write))\b/i.test(command);
    return {
      ...execute,
      complexity: image || cli ? "complex" : "simple",
      reason: image ? "image_intent" : "tool_intent",
      toolNames: [tool],
      thinking: cli ? "auto" : "off"
    };
  }
  if (tool || /^(?:shell\.|file\.|mv\b|rm\b|cp\b|mkdir\b|curl\b|wget\b|open\b|delete\b|create\b|update\b|install\b|下载|执行|运行|删除|创建|整理|扫描)/i.test(command) ||
      (/^(?:分析|检查|查找)/.test(command) && MULTI_STEP.test(command))) {
    // Known tools and explicit commands already have a deterministic route,
    // even when the request also asks for a follow-up summary.
    const needsModelRoute = !tool && (command.length > 16 || /这些|那些|之前的|上次的|过期|没用|不需要/.test(command)) &&
      /^(整理|扫描|检查|查找|分析|创建|删除|下载|create\b|delete\b|update\b)/i.test(command);
    return { ...execute, reason: "tool_intent", needsModelRoute };
  }
  if (text.length <= 40 && GREETING.test(text)) {
    return { ...simple, intent: "conversation", reason: "chitchat" };
  }
  if (options?.hasObservations) return { ...execute, reason: "has_observations" };
  if (text.length <= 80 && (/[?？]$/.test(text) || text.length <= 24) &&
      !/(文件|目录|路径|命令|终端|shell|代码库|仓库)/i.test(text)) {
    return { ...simple, intent: "information", reason: "short_question" };
  }
  return { ...simple, intent: "information", source: "default", reason: "gray_zone", needsModelRoute: true };
}

export const ROUTE_SYSTEM_PROMPT = `Classify the latest user request. Return one JSON object only:
{"intent":"conversation|capability_query|information|planning|execution","complexity":"simple|complex","reason":"short"}
Only execution requests authorize actions or inspecting external state. Questions about abilities,
plans, explanations and hypothetical actions do not. Judge complexity independently by reasoning effort.`;

const intents: TaskIntent[] = ["conversation", "capability_query", "information", "planning", "execution"];

/** Restore a model turn after restart without classifying the same request again. */
export function restoreModelRoute(saved?: Record<string, unknown>): RouteResult | undefined {
  if (saved?.["execution_mode"] !== "model") return;
  const intent = intents.find(value => value === saved["intent"]);
  const complexity = saved["complexity"];
  if (!intent || (complexity !== "simple" && complexity !== "complex")) return;
  const mode = saved["tool_mode"];
  const names = saved["tool_names"];
  const thinking = saved["thinking"];
  return {
    intent, complexity, source: "default", reason: "resumed",
    thinking: thinking === "on" || thinking === "off" ? thinking : undefined,
    toolNames: mode === "full" ? undefined :
      mode === "selective" && Array.isArray(names) && names.every(name => typeof name === "string") ? names : []
  };
}

export function parseModelRouteJson(raw: string): RouteResult | null {
  try {
    const obj = JSON.parse(raw);
    if (!obj || typeof obj !== "object" || Array.isArray(obj) ||
        Object.keys(obj).some(k => !["intent", "complexity", "route", "reason", "skillId"].includes(k)) ||
        ("skillId" in obj && (typeof obj.skillId !== "string" || !obj.skillId.trim()))) return null;
    const complexity = (obj.complexity ?? obj.route ?? "").toLowerCase();
    if (complexity !== "simple" && complexity !== "complex") return null;
    // A bare complexity from a legacy or malformed classifier never grants tools.
    const intent = intents.find((value) => value === obj.intent) ?? "information";
    return {
      complexity, intent, source: "model",
      ...(typeof obj.skillId === "string" ? {skillId: obj.skillId} : {}),
      reason: typeof obj.reason === "string" ? obj.reason.slice(0, 100) : "model_route"
    };
  } catch {
    return null;
  }
}

export function classifyFromMessages(
  messages: { role: string; content: string }[],
  options?: { hasActiveSkill?: boolean; hasObservations?: boolean }
): RouteResult {
  const last = messages.findLast((message) => message.role === "user");
  return classifyTaskHeuristic(last?.content ?? "", options);
}
