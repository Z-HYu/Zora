import type { ModelStreamEvent } from "../../models/types";
import type { AgentModelResult, ToolCallRequest } from "../run/state";

/** 将模型输出流还原为助手回复或工具请求时使用的标识、续写上下文和回调。 */
export interface CollectOptions {
  /** 解析出的工具请求所属的运行 ID。 */
  runId: string;
  /** 文本增量和最终回复共用的消息 ID。续写时传入原消息 ID，省略时生成新 ID。 */
  messageId?: string;
  /** 当前激活的技能 ID，随解析出的工具请求传递。 */
  skillId?: string;
  /** 已显示的回复前缀，保留未闭合的 Markdown 代码围栏，续写时不重复推送。 */
  replyPrefix?: string;
  /** 提示中提供给模型的续写片段。仅移除输出开头的完整匹配，空串或省略时不去重。 */
  echoPrefix?: string;
  /** 按顺序接收新增的可见正文。解析器会等待回调完成再继续读取。 */
  onDelta?: (messageId: string, delta: string) => void | Promise<void>;
  /** 单独接收模型返回的推理摘要片段，回调完成后再处理同一分块中的正文。 */
  onReasoningDelta?: (delta: string) => void | Promise<void>;
}

const TOOL_OPEN = "<<<tool_call>>>";
const TOOL_BLOCK_RE = /^<<<tool_call>>>\s*([\s\S]*?)\s*<<<end>>>/i;

// Hold only a possible delimiter between chunks. A complete tool envelope is
// parsed at end of stream, never sent as assistant Markdown.
function visibleTextEnd(text: string, from: number): number {
  for (let i = text.indexOf("<", from); i >= 0; i = text.indexOf("<", i + 1)) {
    const token = text.slice(i, i + TOOL_OPEN.length).toLowerCase();
    if (!TOOL_OPEN.startsWith(token)) continue;
    if (token.length < TOOL_OPEN.length) return i;
    // Quoted examples in Markdown are data, not actions.
    const prefix = text.slice(0, i);
    const fences = prefix.match(/^[ \t]*(?:```|~~~)/gm);
    if (fences && fences.length % 2 !== 0) continue;
    const inline = prefix.slice(prefix.lastIndexOf("\n") + 1).match(/`+/g);
    if (!inline || inline.length % 2 === 0) return i;
  }
  return text.length;
}

/**
 * 汇总模型输出，优先采用结构化工具调用，其次解析正文中的工具标记，否则返回最终文本。
 * 模型流报错或增量回调失败时中止解析并向调用方抛出错误。
 */
export async function collectModelResult(
  stream: AsyncIterable<ModelStreamEvent>,
  options: CollectOptions
): Promise<AgentModelResult> {
  const messageId = options.messageId ?? crypto.randomUUID();
  let text = options.replyPrefix ?? "";
  let sent = text.length;
  const echo = options.echoPrefix ?? "";
  let matched = 0;
  let inToolBlock = false;
  /** 保留流中最后一个结构化调用。运行时另行分配调用 ID，避免复用模型提供的标识。 */
  let structuredTool: { name: string; arguments: unknown; id?: string } | undefined;

  for await (const chunk of stream) {
    if (chunk.error) {
      throw new Error(chunk.error);
    }
    if (chunk.toolCall) {
      structuredTool = chunk.toolCall;
    }
    if (chunk.reasoning) {
      await options.onReasoningDelta?.(chunk.reasoning);
    }
    if (chunk.text) {
      let delta = chunk.text;
      // Drop only a complete leading replay. A shared beginning can also be
      // the start of a legitimate new sentence, even across chunk boundaries.
      if (matched < echo.length) {
        if (echo.startsWith(delta, matched)) {
          matched += delta.length;
          continue;
        }
        const rest = echo.slice(matched);
        delta = delta.startsWith(rest) ? delta.slice(rest.length) : echo.slice(0, matched) + delta;
        matched = echo.length;
      }
      text += delta;
      if (!inToolBlock) {
        const end = visibleTextEnd(text, sent);
        if (end > sent) await options.onDelta?.(messageId, text.slice(sent, end));
        sent = end;
        inToolBlock = text.length - sent >= TOOL_OPEN.length;
      }
    }
  }

  if (matched > 0 && matched < echo.length) {
    const suffix = echo.slice(0, matched);
    text += suffix;
    await options.onDelta?.(messageId, suffix);
    sent = text.length;
  }
  if (structuredTool) {
    const toolCall: ToolCallRequest = {
      id: crypto.randomUUID(),
      runId: options.runId,
      toolName: structuredTool.name,
      input: structuredTool.arguments ?? {},
      skillId: options.skillId,
      createdAt: Date.now()
    };
    return { type: "tool_call", text: text.slice(0, sent), toolCall };
  }

  const match = inToolBlock ? text.slice(sent).match(TOOL_BLOCK_RE) : null;
  if (match?.[1]) {
    try {
      /** 文本协议兼容两种字段命名，同时提供时优先取 `name` 和 `input`。 */
      const parsed = JSON.parse(match[1].trim()) as {
        name?: string;
        tool?: string;
        input?: unknown;
        arguments?: unknown;
      };
      const name = parsed.name ?? parsed.tool;
      if (name) {
        const toolCall: ToolCallRequest = {
          id: crypto.randomUUID(),
          runId: options.runId,
          toolName: name,
          input: parsed.input ?? parsed.arguments ?? {},
          skillId: options.skillId,
          createdAt: Date.now()
        };
        return { type: "tool_call", text: text.slice(0, sent), toolCall };
      }
    } catch {
      // fall through to final
    }
  }

  // Preserve literal '<', incomplete markers and ordinary non-protocol text.
  if (sent < text.length) await options.onDelta?.(messageId, text.slice(sent));
  return { type: "final", messageId, text };
}
