import { afterEach, beforeEach, expect, test } from "bun:test";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { estimateMessagesTokens } from "../src/agent/context/compactor";
import { contextBuilder } from "../src/agent/context/context-builder";
import { EventBus } from "../src/events/bus";
import { AgentRunner } from "../src/agent/runner";
import { RunStore } from "../src/agent/run/store";
import { initDatabase } from "../src/database/db";
import { messageRepository, threadRepository } from "../src/database/repository";
import type { ZoraEvent } from "../src/events/protocol";
import {
  buildAnthropicMessagesUrl,
  buildAnthropicPayload,
  buildGeminiNativePayload,
  buildGeminiNativeStreamUrl,
  buildOllamaNativeChatUrl,
  buildOllamaNativePayload,
  buildOpenAIChatUrl,
  OpenAICompatibleBackend,
  resolveRequestStyle
} from "../src/models/openai";

const PNG_1X1_BASE64 =
  "iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAYAAADED76LAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==";

let tmpDir = "";
const createdThreadIds: string[] = [];
const originalFetch = globalThis.fetch;

beforeEach(() => {
  initDatabase();
  tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "zora-mm-test-"));
});

afterEach(() => {
  globalThis.fetch = originalFetch;
  while (createdThreadIds.length > 0) {
    threadRepository.deleteThread(createdThreadIds.pop()!);
  }
  if (tmpDir && fs.existsSync(tmpDir)) {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});

test("RunStore preserves image/file attachments across follow-up and cold hydration without storing base64 in SQLite", () => {
  const imgPath = path.join(tmpDir, "photo.png");
  fs.writeFileSync(imgPath, Buffer.from(PNG_1X1_BASE64, "base64"));

  const store = new RunStore();
  const state = store.create({
    input: [
      { type: "text", text: "图片中有什么" },
      { type: "image", uri: imgPath, path: imgPath, mime: "image/png", name: "photo.png", size: 70 }
    ],
    privacyMode: "allow_cloud"
  });
  createdThreadIds.push(state.threadId);

  expect(state.messages).toHaveLength(1);
  expect(state.messages[0]?.attachments).toEqual([
    {
      kind: "image",
      name: "photo.png",
      path: imgPath,
      uri: imgPath,
      mime: "image/png",
      size: 70
    }
  ]);

  const firstMsg = state.messages[0]!;
  messageRepository.addMessage(firstMsg.id, state.id, "user", {
    text: firstMsg.content,
    attachments: firstMsg.attachments
  });

  const hydrated = new RunStore().hydrateFromDb(state.id);
  expect(hydrated).not.toBeNull();
  expect(hydrated!.messages[0]?.attachments).toEqual(firstMsg.attachments);

  // A new execution on the same thread receives the prior user attachments.
  store.setStatus(state.id, "completed");
  const updated = new RunStore().create({
    threadId: state.threadId,
    input: [
      { type: "text", text: "对比这张" },
      { type: "file", path: path.join(tmpDir, "spec.pdf"), name: "spec.pdf" }
    ],
    privacyMode: "allow_cloud"
  });
  expect(updated.id).not.toBe(state.id);
  expect(updated.messages[0]?.attachments).toEqual(firstMsg.attachments);
  expect(updated.messages.at(-1)?.attachments?.[0]).toMatchObject({
    kind: "file",
    name: "spec.pdf"
  });
});

test("ContextBuilder constructs multimodal image_url parts, bounds token estimate, and Anthropic translates base64 source", () => {
  const imgPath = path.join(tmpDir, "scene.png");
  fs.writeFileSync(imgPath, Buffer.from(PNG_1X1_BASE64, "base64"));
  const missingPath = path.join(tmpDir, "missing.jpg");

  const store = new RunStore();
  const state = store.create({
    input: [
      { type: "text", text: "图片中有什么" },
      { type: "image", uri: imgPath, path: imgPath, mime: "image/png", name: "scene.png" },
      { type: "image", uri: missingPath, path: missingPath, mime: "image/jpeg", name: "missing.jpg" }
    ],
    privacyMode: "allow_cloud",
    contextWindow: 16384
  });
  createdThreadIds.push(state.threadId);

  for (const ctx of [
    contextBuilder.buildSimple(state, undefined, { enableMemoryRecall: false }),
    contextBuilder.build(state, undefined, { enableMemoryRecall: false })
  ]) {
    const userMsg = ctx.messages.find((m) => m.role === "user");
    expect(userMsg).toBeDefined();
    expect(Array.isArray(userMsg!.content)).toBe(true);
    const parts = userMsg!.content as Array<{ type: string; text?: string; image_url?: { url: string } }>;
    const textPart = parts.find((p) => p.type === "text");
    const imgPart = parts.find((p) => p.type === "image_url");
    expect(textPart?.text).toContain("图片中有什么");
    expect(textPart?.text).toContain("missing.jpg");
    expect(imgPart?.image_url?.url).toBe(`data:image/png;base64,${PNG_1X1_BASE64}`);

    // Token estimator accounts fixed ~1000 vision tokens rather than overflowing with huge base64 strings
    const hugeBase64 = "A".repeat(200_000);
    const estimated = estimateMessagesTokens([
      {
        role: "user",
        content: [
          { type: "text", text: "hi" },
          { type: "image_url", image_url: { url: `data:image/png;base64,${hugeBase64}` } }
        ]
      }
    ]);
    expect(estimated).toBeGreaterThanOrEqual(1000);
    expect(estimated).toBeLessThan(1200);

    const anthropic = buildAnthropicPayload("claude-sonnet-4-5", {
      model: "claude",
      messages: ctx.messages
    });
    const anthropicMsgs = anthropic["messages"] as Array<{
      role: string;
      content: Array<{ type: string; source?: { type: string; media_type?: string; data?: string } }>;
    }>;
    const imgBlock = anthropicMsgs[0]?.content.find((b) => b.type === "image");
    expect(imgBlock).toEqual({
      type: "image",
      source: {
        type: "base64",
        media_type: "image/png",
        data: PNG_1X1_BASE64
      }
    });
  }
});

test("AgentRunner emits message.started with attachments payload", async () => {
  const imgPath = path.join(tmpDir, "upload.jpg");
  fs.writeFileSync(imgPath, Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10]));

  const bus = new EventBus();
  const captured: ZoraEvent[] = [];
  const unsubscribe = bus.subscribe((evt) => {
    captured.push(evt);
  });
  try {
    const runner = new AgentRunner({ events: bus, eventDelayMs: 0 });
    const state = runner.createRun({
      input: [
        { type: "text", text: "hi" },
        { type: "image", uri: imgPath, path: imgPath, mime: "image/jpeg", name: "upload.jpg", size: 6 }
      ],
      privacyMode: "allow_cloud"
    });
    createdThreadIds.push(state.threadId);

    await runner.startRun(state.id);

    const startedUser = captured.find(
      (e) =>
        e.type === "message.started" &&
        (e.payload as Record<string, unknown>)["role"] === "user"
    );
    expect(startedUser).toBeDefined();
    expect((startedUser!.payload as Record<string, unknown>)["attachments"]).toEqual([
      {
        kind: "image",
        name: "upload.jpg",
        path: imgPath,
        uri: imgPath,
        mime: "image/jpeg",
        size: 6
      }
    ]);
  } finally {
    unsubscribe();
  }
});

test("protocol router and URL builders cover all 10 Model Settings chat vendors", () => {
  // OpenAI-compatible vendors from Model Settings
  const openaiCases: Array<[string, Parameters<typeof resolveRequestStyle>[1], string]> = [
    ["https://api.openai.com/v1", "openai", "https://api.openai.com/v1/chat/completions"],
    ["https://api.deepseek.com/v1", "deepseek", "https://api.deepseek.com/v1/chat/completions"],
    [
      "https://generativelanguage.googleapis.com/v1beta/openai",
      "gemini",
      "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions"
    ],
    ["https://open.bigmodel.cn/api/paas/v4", "zhipu", "https://open.bigmodel.cn/api/paas/v4/chat/completions"],
    [
      "https://dashscope.aliyuncs.com/compatible-mode/v1",
      "qwen",
      "https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions"
    ],
    ["https://api.moonshot.cn/v1", "moonshot", "https://api.moonshot.cn/v1/chat/completions"],
    ["https://api.minimax.chat/v1", "minimax", "https://api.minimax.chat/v1/chat/completions"],
    ["http://localhost:11434/v1", "ollama", "http://localhost:11434/v1/chat/completions"],
    ["http://localhost:1234/v1", "openai_compatible", "http://localhost:1234/v1/chat/completions"]
  ];
  for (const [endpoint, provider, expectedUrl] of openaiCases) {
    expect(resolveRequestStyle(endpoint, provider)).toBe("openai_chat");
    expect(buildOpenAIChatUrl(endpoint)).toBe(expectedUrl);
  }

  // Anthropic & /anthropic compatibility endpoints (e.g. DeepSeek, MiniMax)
  expect(resolveRequestStyle("https://api.anthropic.com", "anthropic")).toBe("anthropic_messages");
  expect(buildAnthropicMessagesUrl("https://api.anthropic.com")).toBe(
    "https://api.anthropic.com/v1/messages"
  );
  expect(buildAnthropicMessagesUrl("https://api.anthropic.com/v1")).toBe(
    "https://api.anthropic.com/v1/messages"
  );
  expect(resolveRequestStyle("https://api.deepseek.com/anthropic", "deepseek")).toBe(
    "anthropic_messages"
  );
  expect(buildAnthropicMessagesUrl("https://api.deepseek.com/anthropic")).toBe(
    "https://api.deepseek.com/anthropic/v1/messages"
  );
  expect(resolveRequestStyle("https://api.minimaxi.com/anthropic", "minimax")).toBe(
    "anthropic_messages"
  );
  expect(buildAnthropicMessagesUrl("https://api.minimaxi.com/anthropic")).toBe(
    "https://api.minimaxi.com/anthropic/v1/messages"
  );

  // Gemini native vs OpenAI compat
  expect(
    resolveRequestStyle("https://generativelanguage.googleapis.com/v1beta", "gemini")
  ).toBe("gemini_native");
  expect(
    buildGeminiNativeStreamUrl("https://generativelanguage.googleapis.com/v1beta", "gemini-2.5-flash")
  ).toBe(
    "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:streamGenerateContent?alt=sse"
  );

  // Ollama native vs /v1 OpenAI compat
  expect(resolveRequestStyle("http://localhost:11434", "ollama")).toBe("ollama_native");
  expect(buildOllamaNativeChatUrl("http://localhost:11434")).toBe(
    "http://localhost:11434/api/chat"
  );
  expect(buildOllamaNativeChatUrl("http://localhost:11434/api")).toBe(
    "http://localhost:11434/api/chat"
  );
});

test("Gemini native and Ollama native multimodal payloads & streaming work end-to-end", async () => {
  const dataUrl = `data:image/png;base64,${PNG_1X1_BASE64}`;

  // 1. Gemini native payload merges adjacent user turns and encodes inlineData
  const geminiPayload = buildGeminiNativePayload({
    model: "gemini-2.5-flash",
    messages: [
      { role: "system", content: "You are concise." },
      { role: "user", content: "Memory context" },
      {
        role: "user",
        content: [
          { type: "text", text: "What is in this photo?" },
          { type: "image_url", image_url: { url: dataUrl } }
        ]
      }
    ]
  });
  expect(geminiPayload["systemInstruction"]).toEqual({
    parts: [{ text: "You are concise." }]
  });
  expect(geminiPayload["contents"]).toEqual([
    {
      role: "user",
      parts: [
        { text: "Memory context" },
        { text: "What is in this photo?" },
        { inlineData: { mimeType: "image/png", data: PNG_1X1_BASE64 } }
      ]
    }
  ]);

  // 2. Gemini native SSE streaming with x-goog-api-key + thought/text parts
  let capturedUrl = "";
  let capturedHeaders: Record<string, string> = {};
  let capturedBody: Record<string, unknown> = {};
  globalThis.fetch = (async (input: string | URL | Request, init?: RequestInit) => {
    capturedUrl = String(input);
    capturedHeaders = (init?.headers as Record<string, string>) ?? {};
    capturedBody = JSON.parse(String(init?.body ?? "{}"));
    const sse =
      `data: ${JSON.stringify({ candidates: [{ content: { parts: [{ text: "analyzing...", thought: true }] } }] })}\n` +
      `data: ${JSON.stringify({ candidates: [{ content: { parts: [{ text: "A tiny green square." }] } }] })}\n`;
    return new Response(sse, { status: 200, headers: { "Content-Type": "text/event-stream" } });
  }) as unknown as typeof fetch;

  const geminiBackend = new OpenAICompatibleBackend(
    "gem_native",
    "Gemini",
    "https://generativelanguage.googleapis.com/v1beta",
    "AIzaTestKey",
    "gemini-2.5-flash",
    "gemini"
  );
  const gemChunks: Array<{ text?: string; reasoning?: string; error?: string }> = [];
  for await (const c of geminiBackend.generateStream({
    model: "gem_native",
    messages: [
      {
        role: "user",
        content: [
          { type: "text", text: "Describe" },
          { type: "image_url", image_url: { url: dataUrl } }
        ]
      }
    ]
  })) {
    gemChunks.push(c);
  }
  expect(capturedUrl).toBe(
    "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:streamGenerateContent?alt=sse"
  );
  expect(capturedHeaders["x-goog-api-key"]).toBe("AIzaTestKey");
  expect(capturedBody["contents"]).toBeDefined();
  expect(gemChunks.some((c) => c.reasoning === "analyzing...")).toBe(true);
  expect(gemChunks.some((c) => c.text === "A tiny green square.")).toBe(true);

  // 3. Ollama native payload + NDJSON streaming
  const ollamaPayload = buildOllamaNativePayload("llava", {
    model: "llava",
    messages: [
      {
        role: "user",
        content: [
          { type: "text", text: "Inspect image" },
          { type: "image_url", image_url: { url: dataUrl } }
        ]
      }
    ]
  });
  expect(ollamaPayload["messages"]).toEqual([
    {
      role: "user",
      content: "Inspect image",
      images: [PNG_1X1_BASE64]
    }
  ]);

  globalThis.fetch = (async (input: string | URL | Request, init?: RequestInit) => {
    capturedUrl = String(input);
    capturedHeaders = (init?.headers as Record<string, string>) ?? {};
    const ndjson =
      `${JSON.stringify({ message: { role: "assistant", thinking: "checking pixels" }, done: false })}\n` +
      `${JSON.stringify({ message: { role: "assistant", content: "Looks green." }, done: true })}\n`;
    return new Response(ndjson, { status: 200, headers: { "Content-Type": "application/x-ndjson" } });
  }) as unknown as typeof fetch;

  const ollamaBackend = new OpenAICompatibleBackend(
    "oll_native",
    "Ollama",
    "http://localhost:11434",
    "ollama",
    "llava",
    "ollama"
  );
  const ollChunks: Array<{ text?: string; reasoning?: string; error?: string }> = [];
  for await (const c of ollamaBackend.generateStream({
    model: "oll_native",
    messages: [
      {
        role: "user",
        content: [
          { type: "text", text: "Inspect image" },
          { type: "image_url", image_url: { url: dataUrl } }
        ]
      }
    ]
  })) {
    ollChunks.push(c);
  }
  expect(capturedUrl).toBe("http://localhost:11434/api/chat");
  expect(capturedHeaders["Authorization"]).toBeUndefined();
  expect(ollChunks.some((c) => c.reasoning === "checking pixels")).toBe(true);
  expect(ollChunks.some((c) => c.text === "Looks green.")).toBe(true);

  // 4. Text-only endpoint rejecting image_url surfaces helpful Chinese guidance
  globalThis.fetch = (async () =>
    new Response(
      '{"error":{"message":"Failed to deserialize the JSON body into the target type: messages[1]: unknown variant `image_url`, expected `text`"}}',
      { status: 400 }
    )) as unknown as typeof fetch;

  const textOnlyBackend = new OpenAICompatibleBackend(
    "ds_chat",
    "DeepSeek",
    "https://api.deepseek.com/v1",
    "sk-test",
    "deepseek-chat",
    "deepseek"
  );
  let surfacedError = "";
  for await (const c of textOnlyBackend.generateStream({
    model: "ds_chat",
    messages: [
      {
        role: "user",
        content: [
          { type: "text", text: "图片中有什么" },
          { type: "image_url", image_url: { url: dataUrl } }
        ]
      }
    ]
  })) {
    if (c.error) surfacedError = c.error;
  }
  expect(surfacedError).toContain("不支持图片多模态输入");
  expect(surfacedError).toContain("HTTP 400");
});
