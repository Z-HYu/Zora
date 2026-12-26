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

function parseHeuristicTool(prompt: string): { name: string; input: unknown } | null {
  const lower = prompt.toLowerCase().trim();
  // Ignore tool_result injected messages
  if (prompt.includes("[tool_result") || prompt.startsWith("Recent observations:")) {
    return null;
  }

  if (lower.startsWith("read ") || lower.startsWith("file.read ")) {
    const filePath = prompt.substring(prompt.indexOf(" ") + 1).trim();
    return { name: "file.read", input: { path: filePath } };
  }
  if (lower.startsWith("write ") || lower.startsWith("file.write ")) {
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
    return { name: "file.write", input: { path: filePath, content } };
  }
  if (
    lower.startsWith("run ") ||
    lower.startsWith("shell.run ") ||
    lower.startsWith("exec ")
  ) {
    const command = prompt.substring(prompt.indexOf(" ") + 1).trim();
    return { name: "shell.run", input: { command } };
  }
  if (
    lower.startsWith("screenshot") ||
    lower.startsWith("screen.capture") ||
    lower.includes("截图")
  ) {
    return { name: "screen.capture", input: {} };
  }
  if (
    lower.startsWith("image.generate ") ||
    lower.includes("生成图片") ||
    lower.includes("生成一张") ||
    lower.includes("画一张") ||
    lower.includes("画一只") ||
    lower.includes("文生图")
  ) {
    return {
      name: "image.generate",
      input: {
        prompt: prompt
          .replace(/^image\.generate\s+/i, "")
          .trim() || "abstract geometric poster"
      }
    };
  }
  return null;
}

export class MockBackend implements ModelBackend {
  id = "mock-backend";
  name = "Mock Local Model";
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
      yield* emitReasoning("根据工具返回结果整理结论。");
      const reply =
        prompt.includes("ERROR:") || prompt.includes("denied")
          ? `[Mock] 工具执行未成功：${prompt.slice(0, 200)}`
          : `[Mock] 已根据工具结果完成任务。\n${prompt.slice(0, 400)}`;
      for (const chunk of remaining(reply).split(/(?=。|！|，|\n| )/)) {
        if (!chunk) continue;
        await new Promise((r) => setTimeout(r, 10));
        yield { text: chunk, done: false };
      }
      yield { done: true };
      return;
    }

    // First turn: heuristic tool call from user intent
    const tool = request.policy?.allowTools === false ? null : parseHeuristicTool(prompt);
    if (tool) {
      yield* emitReasoning(`识别到需要调用工具 ${tool.name}。`);
      yield {
        toolCall: {
          id: `mock_tool_${Date.now().toString(36)}`,
          name: tool.name,
          arguments: tool.input
        },
        done: false
      };
      yield { done: true };
      return;
    }

    yield* emitReasoning("理解用户问题，准备用本地 mock 模型直接回复。");
    const reply = `[Mock Response] 这是对您的指令“${prompt}”的模拟回复。Zora 本地 mock 模型正在流式输出。`;
    const chunks = remaining(reply).split(/(?=。|！|，| )/);
    for (const chunk of chunks) {
      await new Promise((r) => setTimeout(r, 10));
      yield { text: chunk, done: false };
    }
    yield { done: true };
  }
}
