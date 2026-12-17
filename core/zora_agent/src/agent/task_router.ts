/**
 * L1 + L2 task complexity router (docs/agent-task-routing.md R5).
 */

import type { TaskComplexity } from "../models/policy";

export interface RouteResult {
  complexity: TaskComplexity;
  source: "heuristic" | "model" | "default";
  reason: string;
  /** Gray zone: Runner may call model classifier (L2). */
  needsModelRoute?: boolean;
}

const TOOLISH =
  /^(read|write|run|exec|shell\.|file\.|ls\b|cat\b|rm\b|mv\b|cp\b|mkdir\b|curl\b|wget\b|open\b|delete\b|create\b|update\b|install\b|下载|写入|读取|执行|运行|删除|创建|打开文件)/i;

const IMAGE_INTENT =
  /(?:^|\s)(?:image\.generate\b|文生图|出图|(?:帮我|请)?(?:画|绘制|生成)(?:一[张幅个只]|几张)?.*?(?:图|图片|图像|海报|插画|封面|壁纸|头像|配图|照片|猫|狗|风景|海报|LOGO)|(?:draw|generate|create|paint|render)\b.*?\b(?:image|picture|photo|poster|illustration|logo|wallpaper|artwork|drawing|cat|dog)\b)/i;

const SIMPLE_HINT =
  /^(你好|您好|hi\b|hello\b|hey\b|谢谢|thank|再见|bye|你是谁|介绍一下|what are you|who are you|帮助|help\b)/i;

export function classifyTaskHeuristic(
  userText: string,
  options?: { hasActiveSkill?: boolean; hasObservations?: boolean }
): RouteResult {
  const text = userText.trim();
  if (!text) {
    return { complexity: "simple", source: "heuristic", reason: "empty_input" };
  }
  if (options?.hasObservations) {
    return { complexity: "complex", source: "heuristic", reason: "has_observations" };
  }
  if (options?.hasActiveSkill) {
    return { complexity: "complex", source: "heuristic", reason: "active_skill" };
  }
  if (TOOLISH.test(text) || parsePathLikeTool(text)) {
    return { complexity: "complex", source: "heuristic", reason: "tool_intent" };
  }
  if (IMAGE_INTENT.test(text)) {
    return { complexity: "complex", source: "heuristic", reason: "image_intent" };
  }
  if (text.length <= 40 && SIMPLE_HINT.test(text)) {
    return { complexity: "simple", source: "heuristic", reason: "chitchat" };
  }
  if (
    text.length <= 80 &&
    (text.endsWith("?") || text.endsWith("？") || text.length <= 24) &&
    !/\b(文件|目录|路径|命令|终端|shell|代码库|仓库)\b/i.test(text)
  ) {
    return { complexity: "simple", source: "heuristic", reason: "short_question" };
  }
  // Gray zone → L2 model route (or default simple if L2 skipped/fails)
  return {
    complexity: "simple",
    source: "default",
    reason: "gray_zone",
    needsModelRoute: true
  };
}

export const ROUTE_SYSTEM_PROMPT = `You are a task router for a local agent.
Classify the user's latest message as:
- "simple": chitchat, general Q&A, explanations — answer in plain text, no tools
- "complex": needs files, shell, image generation, system actions, multi-step automation, or tools

Reply with ONLY one JSON object, no markdown:
{"complexity":"simple"|"complex","reason":"short"}`;

export function parseModelRouteJson(raw: string): RouteResult | null {
  const trimmed = raw.trim();
  try {
    const start = trimmed.indexOf("{");
    const end = trimmed.lastIndexOf("}");
    if (start < 0 || end <= start) return null;
    const obj = JSON.parse(trimmed.slice(start, end + 1)) as {
      complexity?: string;
      route?: string;
      reason?: string;
    };
    const c = (obj.complexity ?? obj.route ?? "").toLowerCase();
    if (c === "simple" || c === "complex") {
      return {
        complexity: c,
        source: "model",
        reason: obj.reason ?? "model_route"
      };
    }
  } catch {
    // ignore
  }
  if (/\bcomplex\b|复杂|需要工具|tool/i.test(trimmed) && !/\bsimple\b|简单/i.test(trimmed)) {
    return { complexity: "complex", source: "model", reason: "model_keyword" };
  }
  if (/\bsimple\b|简单|直接回答/i.test(trimmed)) {
    return { complexity: "simple", source: "model", reason: "model_keyword" };
  }
  return null;
}

function parsePathLikeTool(text: string): boolean {
  const lower = text.toLowerCase();
  return (
    lower.startsWith("read ") ||
    lower.startsWith("write ") ||
    lower.startsWith("run ") ||
    lower.startsWith("file.") ||
    lower.startsWith("shell.")
  );
}

export function classifyFromMessages(
  messages: { role: string; content: string }[],
  options?: { hasActiveSkill?: boolean; hasObservations?: boolean }
): RouteResult {
  let last = "";
  for (let i = messages.length - 1; i >= 0; i--) {
    if (messages[i]?.role === "user") {
      last = messages[i]!.content;
      break;
    }
  }
  return classifyTaskHeuristic(last, options);
}
