import { t } from "../i18n/locale";
import { normalizeLegacyToolName } from "../tools/tool-name";
import type { ModelBackend, ModelRequest, ModelStreamEvent } from "./types";

function lastUserText(request: ModelRequest): string {
  for (let i = request.messages.length - 1; i >= 0; i--) {
    const msg = request.messages[i];
    if (!msg || msg.role !== "user") continue;
    if (typeof msg.content === "string") return msg.content;
    if (Array.isArray(msg.content)) {
      const txt = msg.content.find((p) => p.type === "text");
      if (txt && "text" in txt) return txt.text;
    }
  }
  return "";
}

/** Parse the mock backend's explicit demo commands. Free text only produces a simulated reply. */
export function parseMockCommand(prompt: string): { name: string; input: unknown } | null {
  const lower = prompt.toLowerCase().trim().replace(/^\S+/, normalizeLegacyToolName);
  // Ignore tool_result injected messages
  if (prompt.includes("[tool_result") || prompt.startsWith("Recent observations:")) {
    return null;
  }

  if (lower.startsWith("read ") || lower.startsWith("file_read ")) {
    const filePath = prompt.substring(prompt.indexOf(" ") + 1).trim();
    return { name: "file_read", input: { path: filePath } };
  }
  if (lower.startsWith("write ") || lower.startsWith("file_write ")) {
    const remaining = prompt.substring(prompt.indexOf(" ") + 1).trim();
    const firstSpace = remaining.indexOf(" ");
    let filePath = remaining;
    let content = "Hello Zora";
    if (firstSpace !== -1) {
      filePath = remaining.substring(0, firstSpace).trim();
      content = remaining.substring(firstSpace + 1).trim();
      if (content.startsWith('"') && content.endsWith('"')) {
        content = content.slice(1, -1);
      }
    }
    return { name: "file_write", input: { path: filePath, content } };
  }
  if (
    lower.startsWith("run ") ||
    lower.startsWith("shell_run ") ||
    lower.startsWith("exec ")
  ) {
    const command = prompt.substring(prompt.indexOf(" ") + 1).trim();
    return { name: "shell_run", input: { command } };
  }
  if (lower === "screenshot" || lower === "screen_capture") {
    return { name: "screen_capture", input: {} };
  }
  if (lower.startsWith("image_generate ")) {
    return { name: "image_generate", input: { prompt: prompt.trim().slice("image_generate ".length).trim() } };
  }
  return null;
}

export class MockBackend implements ModelBackend {
  id = "mock-backend";
  get name() { return t("model.mock"); }
  type = "mock" as const;
  readonly supportsAssistantPrefill = true;

  async *generateStream(request: ModelRequest): AsyncGenerator<ModelStreamEvent, void, unknown> {
    const prompt = lastUserText(request);
    const thinkingOff = request.policy?.thinking === "off";
    const last = request.messages.at(-1);
    const prefix = last?.role === "assistant" && typeof last.content === "string" ? last.content : "";
    const remaining = (reply: string) => reply.startsWith(prefix) ? reply.slice(prefix.length) : reply;

    // Emit a short visible reasoning summary (protocol: reasoning.*) before answer/tool.
    async function* emitReasoning(summary: string) {
      if (thinkingOff) return;
      for (const chunk of summary.split(/(?<=[。！？…])/).filter(Boolean)) {
        await new Promise((r) => setTimeout(r, 8));
        yield { reasoning: chunk, done: false } satisfies ModelStreamEvent;
      }
    }

    // After a tool result, produce a final answer
    if (prompt.startsWith("[tool_result") || prompt.startsWith("Recent observations:")) {
      yield* emitReasoning(t("mock.result"));
      // The status is a protocol field. Neither translated text nor tool output determines success.
      const header = /^\[tool_result [^\n]* status=(\w+)\]\n/.exec(prompt);
      const output = header ? prompt.slice(header[0].length) : prompt.replace(/^Recent observations:\n/, "");
      const failed = header ? header[1] === "failed" || header[1] === "denied"
        : /\((?:tool_failed|user_denied|tool_denied)\)|ERROR:/.test(prompt);
      const reply = failed
        ? t("mock.failed", output.slice(0, 200))
        : t("mock.completed", output.slice(0, 400));
      for (const chunk of remaining(reply).split(/(?=。|！|，|\n| )/)) {
        if (!chunk) continue;
        await new Promise((r) => setTimeout(r, 10));
        yield { text: chunk, done: false };
      }
      yield { done: true };
      return;
    }

    const tool = request.policy?.allowTools === false ? null : parseMockCommand(prompt);
    if (tool) {
      yield* emitReasoning(t("mock.tool", tool.name));
      yield {
        toolCalls: [{
          id: `mock_tool_${Date.now().toString(36)}`,
          name: tool.name,
          arguments: tool.input,
        }],
        done: false
      };
      yield { done: true };
      return;
    }

    yield* emitReasoning(t("mock.reply"));
    const reply = t("mock.message", prompt);
    const chunks = remaining(reply).split(/(?=。|！|，| )/);
    for (const chunk of chunks) {
      await new Promise((r) => setTimeout(r, 10));
      yield { text: chunk, done: false };
    }
    yield { done: true };
  }
}
