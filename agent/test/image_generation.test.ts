import { afterEach, beforeEach, expect, spyOn, test } from "bun:test";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import {
  probeImageDimensions,
  saveBinaryArtifact,
  setArtifactsDir
} from "../src/artifacts";
import { contextBuilder } from "../src/agent/context/context-builder";
import { withLocale } from "../src/i18n/locale";
import { EventBus } from "../src/events/bus";
import { AgentRunner } from "../src/agent/runner";
import { dispatchOutcome } from "../src/agent/execution/tool-outcome";
import { sqlite } from "../src/database/db";
import { eventRepository, threadRepository } from "../src/database/repository";
import type { ZoraEvent } from "../src/events/protocol";
import { parseProvider } from "../src/models/capability";
import {
  createImageProvider,
  DashScopeImageProvider,
  GeminiImageProvider,
  MiniMaxImageProvider,
  OpenAIImageProvider
} from "../src/models/image";
import {
  classifyEndpointNetwork,
  modelRouter,
  validateEndpointPrivacy
} from "../src/models/router";
import { toolRegistry } from "../src/tools/registry";

const PNG_1X1_BASE64 =
  "iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAYAAADED76LAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==";

let tmpArtifacts = "";
const createdModelIds: string[] = [];
const createdThreadIds: string[] = [];
const originalFetch = globalThis.fetch;

beforeEach(() => {
  tmpArtifacts = fs.mkdtempSync(path.join(os.tmpdir(), "zora-img-test-"));
  setArtifactsDir(tmpArtifacts);
});

afterEach(() => {
  globalThis.fetch = originalFetch;
  while (createdThreadIds.length > 0) {
    threadRepository.deleteThread(createdThreadIds.pop()!);
  }
  while (createdModelIds.length > 0) {
    modelRouter.deleteEndpoint(createdModelIds.pop()!);
  }
  modelRouter.activateEndpoint("mock-backend");
  setArtifactsDir(null);
  if (tmpArtifacts && fs.existsSync(tmpArtifacts)) {
    fs.rmSync(tmpArtifacts, { recursive: true, force: true });
  }
});

test("DB migration adds purpose column and isolates chat/image active models", async () => {
  const cols = sqlite
    .query<{ name: string }, []>("PRAGMA table_info(model_endpoints)")
    .all();
  expect(cols.some((c) => c.name === "purpose")).toBe(true);

  const chatProbe = await modelRouter.testEndpoint({
    name: "Chat Mock",
    provider: "mock",
    purpose: "chat",
    endpoint: "local",
    apiKey: "",
    modelId: "mock"
  });
  expect((chatProbe.payload as { ok?: boolean }).ok).toBe(true);
  const chatAdd = modelRouter.addEndpoint({
    name: "Chat Mock",
    provider: "mock",
    purpose: "chat",
    endpoint: "local",
    apiKey: "",
    modelId: "mock",
    probeId: (chatProbe.payload as { probe_id: string }).probe_id
  });
  expect(chatAdd.ok).toBe(true);
  if (!chatAdd.ok) return;
  createdModelIds.push(chatAdd.id);

  const imgProbe = await modelRouter.testEndpoint({
    name: "Mock Image",
    provider: "mock",
    purpose: "image_generation",
    endpoint: "local",
    apiKey: "",
    modelId: "mock-image"
  });
  expect((imgProbe.payload as { ok?: boolean }).ok).toBe(true);
  const imgProbeId = (imgProbe.payload as { probe_id: string }).probe_id;

  // Purpose mismatch probe must be rejected when adding as chat
  const mismatch = modelRouter.addEndpoint({
    name: "Mismatch",
    provider: "mock",
    purpose: "chat",
    endpoint: "local",
    apiKey: "",
    modelId: "mock-image",
    probeId: imgProbeId
  });
  expect(mismatch.ok).toBe(false);

  const imgAdd = modelRouter.addEndpoint({
    name: "Mock Image",
    provider: "mock",
    purpose: "image_generation",
    endpoint: "local",
    apiKey: "",
    modelId: "mock-image",
    probeId: imgProbeId
  });
  expect(imgAdd.ok).toBe(true);
  if (!imgAdd.ok) return;
  createdModelIds.push(imgAdd.id);

  // Adding/activating image model must NOT deactivate active chat model
  const list = modelRouter.getBackendMetadataList();
  const chatEntry = list.find((m) => m.id === chatAdd.id);
  const imgEntry = list.find((m) => m.id === imgAdd.id);
  expect(chatEntry?.purpose).toBe("chat");
  expect(chatEntry?.isActive).toBe(1);
  expect(imgEntry?.purpose).toBe("image_generation");
  expect(imgEntry?.isActive).toBe(1);

  // Activating mock-backend resets chat endpoints without touching image_generation
  modelRouter.activateEndpoint("mock-backend");
  expect(modelRouter.getActiveImageEndpoint()?.id).toBe(imgAdd.id);
});

test("image model.test uses /models check or sample generation without chat ping, and rejects 401", async () => {
  const seenUrls: string[] = [];
  globalThis.fetch = (async (input: string | URL | Request) => {
    const url = typeof input === "string" ? input : input.toString();
    seenUrls.push(url);
    if (url.includes("bad-key")) {
      return new Response("unauthorized", { status: 401 });
    }
    return new Response(JSON.stringify({ data: [] }), {
      status: 200,
      headers: { "Content-Type": "application/json" }
    });
  }) as unknown as typeof fetch;

  const bad = await modelRouter.testEndpoint({
    name: "Bad Image",
    provider: "openai",
    purpose: "image_generation",
    endpoint: "https://bad-key.example/v1",
    apiKey: "sk-bad",
    modelId: "gpt-image-1"
  });
  expect((bad.payload as { ok?: boolean }).ok).toBe(false);
  expect((bad.payload as { error?: { code?: string } }).error?.code).toBe("UNAUTHORIZED");

  const good = await modelRouter.testEndpoint({
    name: "Good Image",
    provider: "openai",
    purpose: "image_generation",
    endpoint: "https://good-img.example/v1",
    apiKey: "sk-ok",
    modelId: "gpt-image-1"
  });
  expect((good.payload as { ok?: boolean }).ok).toBe(true);
  expect(seenUrls.every((u) => !u.includes("/chat/completions"))).toBe(true);
});

test("saveBinaryArtifact writes binary PNG + meta.json and probes PNG/JPEG/WebP dimensions", () => {
  const pngBytes = Uint8Array.from(Buffer.from(PNG_1X1_BASE64, "base64"));
  expect(probeImageDimensions(pngBytes, "image/png")).toEqual({ width: 8, height: 8 });

  // Minimal JPEG SOF0 header (width=320, height=240)
  const jpeg = new Uint8Array([
    0xff, 0xd8, 0xff, 0xc0, 0x00, 0x0b, 0x08, 0x00, 0xf0, 0x01, 0x40, 0x03, 0x01, 0xff, 0xd9
  ]);
  expect(probeImageDimensions(jpeg, "image/jpeg")).toEqual({ width: 320, height: 240 });

  // Minimal WebP VP8X header (width=640, height=480 -> stored minus 1)
  const webp = new Uint8Array(30);
  webp.set(Buffer.from("RIFF", "ascii"), 0);
  webp.set(Buffer.from("WEBPVP8X", "ascii"), 8);
  webp[24] = 639 & 0xff;
  webp[25] = (639 >> 8) & 0xff;
  webp[26] = 0;
  webp[27] = 479 & 0xff;
  webp[28] = (479 >> 8) & 0xff;
  webp[29] = 0;
  expect(probeImageDimensions(webp, "image/webp")).toEqual({ width: 640, height: 480 });

  const saved = saveBinaryArtifact({
    runId: "run_bin_1",
    toolCallId: "tc_bin_1",
    toolName: "image.generate",
    artifactId: "img_tc_bin_1",
    bytes: pngBytes,
    mime: "image/png",
    modelId: "gpt-image-1",
    provider: "openai",
    prompt: "cyberpunk skyline"
  });
  expect(saved.uri).toBe("artifact://run_bin_1/img_tc_bin_1.png");
  expect(fs.existsSync(saved.absPath)).toBe(true);
  expect(fs.existsSync(`${saved.absPath}.meta.json`)).toBe(true);
  const meta = JSON.parse(fs.readFileSync(`${saved.absPath}.meta.json`, "utf8")) as {
    width?: number;
    height?: number;
    prompt?: string;
  };
  expect(meta.width).toBe(8);
  expect(meta.height).toBe(8);
  expect(meta.prompt).toBe("cyberpunk skyline");
});

test("OpenAIImageProvider handles b64_json & url, avoids retry on errors, and honors AbortSignal", async () => {
  const bodies: Array<Record<string, unknown>> = [];
  let calls = 0;

  globalThis.fetch = (async (input: string | URL | Request, init?: RequestInit) => {
    calls += 1;
    const url = typeof input === "string" ? input : input.toString();
    if (url.endsWith("/images/generations")) {
      const parsed = JSON.parse(String(init?.body ?? "{}")) as Record<string, unknown>;
      bodies.push(parsed);
      if (parsed["model"] === "dall-e-3") {
        return new Response(
          JSON.stringify({ data: [{ url: "https://cdn.example/out.png", revised_prompt: "hi" }] }),
          { status: 200, headers: { "Content-Type": "application/json" } }
        );
      }
      if (parsed["model"] === "fail-once") {
        return new Response("upstream error", { status: 500 });
      }
      return new Response(
        JSON.stringify({ data: [{ b64_json: PNG_1X1_BASE64 }] }),
        { status: 200, headers: { "Content-Type": "application/json" } }
      );
    }
    if (url === "https://cdn.example/out.png") {
      return new Response(Buffer.from(PNG_1X1_BASE64, "base64"), {
        status: 200,
        headers: { "Content-Type": "image/png" }
      });
    }
    throw new Error(`Unexpected URL: ${url}`);
  }) as unknown as typeof fetch;

  const gptImg = new OpenAIImageProvider(
    { provider: "openai", endpoint: "https://api.openai.com/v1", apiKey: "sk-1", modelId: "gpt-image-1" },
    "allow_cloud"
  );
  const res1 = await gptImg.generate({ prompt: "poster" });
  expect(res1).toHaveLength(1);
  expect(res1[0]!.mime).toBe("image/png");
  expect(bodies[0]!["response_format"]).toBeUndefined();

  const dalle = new OpenAIImageProvider(
    { provider: "openai", endpoint: "https://api.openai.com/v1", apiKey: "sk-1", modelId: "dall-e-3" },
    "allow_cloud"
  );
  const res2 = await dalle.generate({ prompt: "cat" });
  expect(res2).toHaveLength(1);
  expect(res2[0]!.width).toBe(8);
  expect(bodies[1]!["response_format"]).toBe("b64_json");

  // Must fail immediately with zero automatic retries (no double billing)
  calls = 0;
  const failing = new OpenAIImageProvider(
    { provider: "openai", endpoint: "https://api.openai.com/v1", apiKey: "sk-1", modelId: "fail-once" },
    "allow_cloud"
  );
  await expect(failing.generate({ prompt: "nope" })).rejects.toThrow("HTTP 500");
  expect(calls).toBe(1);

  const ac = new AbortController();
  ac.abort();
  await expect(gptImg.generate({ prompt: "aborted" }, ac.signal)).rejects.toThrow();
});

test("endpoint privacy classifier and ContextBuilder tool directory", () => {
  expect(classifyEndpointNetwork("local")).toBe("local");
  expect(classifyEndpointNetwork("http://127.0.0.1:8188")).toBe("local");
  expect(classifyEndpointNetwork("http://192.168.1.50:8188")).toBe("lan");
  expect(classifyEndpointNetwork("https://api.openai.com/v1")).toBe("cloud");

  expect(validateEndpointPrivacy("https://api.openai.com/v1", "local_only").allowed).toBe(false);
  expect(validateEndpointPrivacy("http://192.168.1.50:8188", "allow_lan").allowed).toBe(true);
  expect(validateEndpointPrivacy("https://api.openai.com/v1", "allow_lan").allowed).toBe(false);
  expect(validateEndpointPrivacy("https://api.openai.com/v1", "allow_cloud").allowed).toBe(true);

  const ctx = contextBuilder.build({
    id: crypto.randomUUID(),
    threadId: crypto.randomUUID(),
    runSeq: 1,
    userId: "user_local",
    deviceId: "device_local",
    remote: false,
    locale: "zh",
    status: "running",
    input: [],
    messages: [{ id: "u1", role: "user", content: "生成海报", createdAt: 1 }],
    observations: [],
    privacyMode: "local_only",
    budgets: { maxSteps: 10, maxToolCalls: 10, maxRuntimeMs: 60000, maxModelCalls: 10, toolTimeoutMs: 30000 },
    counters: { steps: 0, toolCalls: 0, modelCalls: 0, startedAt: 1 },
    createdAt: 1,
    updatedAt: 1
  }, undefined, { enableMemoryRecall: false });
  expect(ctx.systemPrompt).toContain("Available tools:");
  expect(ctx.systemPrompt).toContain("image.generate");
});

test("image.generate E2E runs without approval, persists binary artifact, blocks cloud on local_only, and aborts on cancelRun", async () => {
  // 1. Register local mock image model and run full AgentRunner E2E
  const mockProbe = await modelRouter.testEndpoint({
    name: "Mock Img",
    provider: "mock",
    purpose: "image_generation",
    endpoint: "local",
    apiKey: "",
    modelId: "mock-image"
  });
  const addedMock = modelRouter.addEndpoint({
    name: "Mock Img",
    provider: "mock",
    purpose: "image_generation",
    endpoint: "local",
    apiKey: "",
    modelId: "mock-image",
    probeId: (mockProbe.payload as { probe_id: string }).probe_id
  });
  expect(addedMock.ok).toBe(true);
  if (!addedMock.ok) return;
  createdModelIds.push(addedMock.id);

  const imgTool = toolRegistry.getTool("image.generate")!;
  expect(imgTool.risk).toBe("low");
  expect(imgTool.timeoutMs).toBe(180_000);

  const events = new EventBus();
  const collected: ZoraEvent[] = [];
  events.subscribe((e) => {
    collected.push(e);
  });
  const runner = new AgentRunner({ events, eventDelayMs: 0 });
  const state = runner.createRun({
    input: [{ type: "text", intent: "image.generate", text: "帮我生成一张赛博朋克城市夜景海报" }],
    privacyMode: "local_only"
  });
  createdThreadIds.push(state.threadId);

  await runner.startRun(state.id);
  expect(state.status).toBe("completed");
  // Must execute without waiting for approval
  expect(collected.some((e) => e.type === "approval.requested")).toBe(false);

  const completedEvt = collected.find((e) => e.type === "tool.completed");
  expect(completedEvt).toBeDefined();
  const resPayload = (completedEvt!.payload as { result?: Record<string, unknown> }).result!;
  expect(resPayload["ok"]).toBe(true);
  expect(String(resPayload["uri"])).toMatch(/^artifact:\/\//);
  expect(fs.existsSync(String(resPayload["path"]))).toBe(true);
  expect(JSON.stringify(resPayload)).not.toContain(PNG_1X1_BASE64);

  const evidence = dispatchOutcome(
    {
      id: "tc-img",
      runId: state.id,
      toolName: "image.generate",
      input: { prompt: "poster" },
      createdAt: Date.now()
    },
    { ok: true, result: resPayload }
  );
  expect(evidence.summary).toContain("artifact://");
  expect(evidence.summary).not.toContain("b64_json");

  // DB replay preserves tool.completed result with path for historical restoration
  const replayed = eventRepository.getEventsForRun(state.id);
  const replayedTool = replayed.find((e) => e.type === "tool.completed");
  expect((replayedTool?.payload as { result?: { path?: string } })?.result?.path).toBe(
    String(resPayload["path"])
  );

  // 2. Cloud image endpoint blocked on local_only AND aborted immediately by cancelRun
  globalThis.fetch = (async () =>
    new Response(JSON.stringify({ data: [] }), { status: 200 })) as unknown as typeof fetch;
  const cloudProbe = await modelRouter.testEndpoint({
    name: "Cloud Img",
    provider: "openai",
    purpose: "image_generation",
    endpoint: "https://api.openai.com/v1",
    apiKey: "sk-test",
    modelId: "gpt-image-1"
  });
  const addedCloud = modelRouter.addEndpoint({
    name: "Cloud Img",
    provider: "openai",
    purpose: "image_generation",
    endpoint: "https://api.openai.com/v1",
    apiKey: "sk-test",
    modelId: "gpt-image-1",
    probeId: (cloudProbe.payload as { probe_id: string }).probe_id
  });
  expect(addedCloud.ok).toBe(true);
  if (!addedCloud.ok) return;
  createdModelIds.push(addedCloud.id);

  // Privacy check blocks cloud image endpoint under local_only
  const privRun = runner.createRun({
    input: [{ type: "text", text: "生成一张图片：测试隐私策略" }],
    privacyMode: "local_only"
  });
  createdThreadIds.push(privRun.threadId);
  await runner.startRun(privRun.id);
  expect(privRun.observations.some((o) => o.kind === "tool_failed")).toBe(true);

  // In-flight cancelRun aborts HTTP fetch immediately under allow_cloud
  let fetchAborted = false;
  globalThis.fetch = ((_: unknown, init?: RequestInit) =>
    new Promise<Response>((_resolve, reject) => {
      init?.signal?.addEventListener("abort", () => {
        fetchAborted = true;
        reject(Object.assign(new Error("aborted"), { aborted: true }));
      });
    })) as unknown as typeof fetch;

  const cancelRunState = runner.createRun({
    input: [{ type: "text", text: "生成一张图片：会被取消" }],
    privacyMode: "allow_cloud"
  });
  createdThreadIds.push(cancelRunState.threadId);
  const spyCloud = spyOn(modelRouter, "getBackend").mockReturnValue(
    modelRouter.getBackend("mock-backend")
  );
  try {
    const startPromise = runner.startRun(cancelRunState.id);
    await new Promise((r) => setTimeout(r, 40));
    runner.cancelRun(cancelRunState.id);
    await startPromise;
    expect(fetchAborted).toBe(true);
    expect(cancelRunState.status).toBe("cancelled");
  } finally {
    spyCloud.mockRestore();
  }
});

test("parseProvider retains new image generation vendors and adapts SiliconFlow / Zhipu payloads", async () => {
  expect(parseProvider("siliconflow")).toBe("siliconflow");
  expect(parseProvider("volcengine")).toBe("volcengine");
  expect(parseProvider("xai")).toBe("xai");
  expect(parseProvider("together")).toBe("together");

  const capturedBodies: Array<{ url: string; body: Record<string, unknown> }> = [];
  const pngBytes = Uint8Array.from(Buffer.from(PNG_1X1_BASE64, "base64"));

  globalThis.fetch = (async (input: string | URL | Request, init?: RequestInit) => {
    const url = typeof input === "string" ? input : input.toString();
    if (url.endsWith("/images/generations")) {
      const parsed = JSON.parse(String(init?.body ?? "{}")) as Record<string, unknown>;
      capturedBodies.push({ url, body: parsed });
      if (url.includes("siliconflow.cn")) {
        return new Response(
          JSON.stringify({ images: [{ url: "https://cdn.example.com/sf.png" }] }),
          { status: 200, headers: { "Content-Type": "application/json" } }
        );
      }
      return new Response(
        JSON.stringify({ data: [{ url: "https://cdn.example.com/zp.png" }] }),
        { status: 200, headers: { "Content-Type": "application/json" } }
      );
    }
    return new Response(pngBytes, {
      status: 200,
      headers: { "Content-Type": "image/png" }
    });
  }) as unknown as typeof fetch;

  const sfProvider = new OpenAIImageProvider(
    {
      provider: "siliconflow",
      endpoint: "https://api.siliconflow.cn/v1",
      apiKey: "sk-sf",
      modelId: "black-forest-labs/FLUX.1-schnell"
    },
    "allow_cloud"
  );
  const sfImages = await sfProvider.generate({
    prompt: "mountain sunset",
    size: "1024x1024",
    count: 2
  });
  expect(sfImages).toHaveLength(1);
  expect(sfImages[0]?.mime).toBe("image/png");
  expect(capturedBodies[0]?.body).toEqual({
    model: "black-forest-labs/FLUX.1-schnell",
    prompt: "mountain sunset",
    image_size: "1024x1024",
    batch_size: 2
  });

  const zhipuProvider = new OpenAIImageProvider(
    {
      provider: "zhipu",
      endpoint: "https://open.bigmodel.cn/api/paas/v4",
      apiKey: "sk-zp",
      modelId: "cogview-4"
    },
    "allow_cloud"
  );
  const zpImages = await zhipuProvider.generate({
    prompt: "ink wash lotus",
    size: "1024x1024"
  });
  expect(zpImages).toHaveLength(1);
  expect(capturedBodies[1]?.body).toEqual({
    model: "cogview-4",
    prompt: "ink wash lotus",
    size: "1024x1024"
  });
  expect("n" in (capturedBodies[1]?.body ?? {})).toBe(false);
});

test("Gemini, xAI, Together, DashScope async, and MiniMax image providers match vendor protocols", async () => {
  expect(
    createImageProvider({
      provider: "gemini",
      endpoint: "https://generativelanguage.googleapis.com/v1beta/openai",
      apiKey: "gm-k",
      modelId: "gemini-2.5-flash-image"
    })
  ).toBeInstanceOf(GeminiImageProvider);
  expect(
    createImageProvider({
      provider: "qwen",
      endpoint: "https://dashscope.aliyuncs.com/api/v1",
      apiKey: "ds-k",
      modelId: "wanx2.1-t2i-turbo"
    })
  ).toBeInstanceOf(DashScopeImageProvider);
  expect(
    createImageProvider({
      provider: "minimax",
      endpoint: "https://api.minimaxi.com/v1",
      apiKey: "mm-k",
      modelId: "image-01"
    })
  ).toBeInstanceOf(MiniMaxImageProvider);

  const calls: Array<{ url: string; method: string; headers: Record<string, string>; body?: Record<string, unknown> }> = [];
  const pngBytes = Uint8Array.from(Buffer.from(PNG_1X1_BASE64, "base64"));
  let dashPollCount = 0;

  globalThis.fetch = (async (input: string | URL | Request, init?: RequestInit) => {
    const url = typeof input === "string" ? input : input.toString();
    const method = (init?.method ?? "GET").toUpperCase();
    const headers = (init?.headers ?? {}) as Record<string, string>;
    const body = init?.body ? (JSON.parse(String(init.body)) as Record<string, unknown>) : undefined;
    calls.push({ url, method, headers, body });

    if (url.includes(":generateContent")) {
      return new Response(
        JSON.stringify({
          candidates: [
            {
              content: {
                parts: [
                  { text: "refined lotus prompt" },
                  { inlineData: { mimeType: "image/png", data: PNG_1X1_BASE64 } }
                ]
              }
            }
          ]
        }),
        { status: 200, headers: { "Content-Type": "application/json" } }
      );
    }

    if (url.includes("generativelanguage.googleapis.com") && url.endsWith("/images/generations")) {
      return new Response(
        JSON.stringify({ data: [{ b64_json: PNG_1X1_BASE64 }] }),
        { status: 200, headers: { "Content-Type": "application/json" } }
      );
    }

    if (url.includes("api.x.ai") || url.includes("api.together.xyz")) {
      return new Response(
        JSON.stringify({ data: [{ b64_json: PNG_1X1_BASE64 }] }),
        { status: 200, headers: { "Content-Type": "application/json" } }
      );
    }

    if (url.endsWith("/image-synthesis")) {
      return new Response(
        JSON.stringify({ output: { task_id: "task_ds_123", task_status: "PENDING" } }),
        { status: 200, headers: { "Content-Type": "application/json" } }
      );
    }

    if (url.endsWith("/api/v1/tasks/task_ds_123")) {
      dashPollCount++;
      if (dashPollCount < 2) {
        return new Response(
          JSON.stringify({ output: { task_status: "RUNNING" } }),
          { status: 200, headers: { "Content-Type": "application/json" } }
        );
      }
      return new Response(
        JSON.stringify({
          output: {
            task_status: "SUCCEEDED",
            results: [{ url: "https://dashscope-result.example.com/out.png" }]
          }
        }),
        { status: 200, headers: { "Content-Type": "application/json" } }
      );
    }

    if (url === "https://dashscope-result.example.com/out.png") {
      return new Response(pngBytes, { status: 200, headers: { "Content-Type": "image/png" } });
    }

    if (url.endsWith("/image_generation")) {
      if (body?.["prompt"] === "trigger error") {
        return new Response(
          JSON.stringify({ base_resp: { status_code: 1004, status_msg: "invalid key" } }),
          { status: 200, headers: { "Content-Type": "application/json" } }
        );
      }
      return new Response(
        JSON.stringify({ base_resp: { status_code: 0 }, data: { image_base64: [PNG_1X1_BASE64] } }),
        { status: 200, headers: { "Content-Type": "application/json" } }
      );
    }

    return new Response(JSON.stringify({ data: [] }), {
      status: 200,
      headers: { "Content-Type": "application/json" }
    });
  }) as unknown as typeof fetch;

  // 1. Gemini native (`gemini-2.5-flash-image` strips `/openai` and hits `:generateContent`)
  const geminiNative = new GeminiImageProvider(
    {
      provider: "gemini",
      endpoint: "https://generativelanguage.googleapis.com/v1beta/openai",
      apiKey: "gm-native-key",
      modelId: "gemini-2.5-flash-image"
    },
    "allow_cloud"
  );
  const gmImgs = await geminiNative.generate({ prompt: "draw lotus" });
  expect(gmImgs).toHaveLength(1);
  expect(gmImgs[0]?.revisedPrompt).toBe("refined lotus prompt");
  expect(calls[0]?.url).toBe(
    "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash-image:generateContent"
  );
  expect(calls[0]?.headers["x-goog-api-key"]).toBe("gm-native-key");
  expect((calls[0]?.body?.["generationConfig"] as { responseModalities?: string[] })?.responseModalities).toEqual([
    "TEXT",
    "IMAGE"
  ]);

  // 2. Imagen (`imagen-3.0-generate-002` uses `/openai/images/generations` + `response_format: "b64_json"` without `size`)
  const imagen = new GeminiImageProvider(
    {
      provider: "gemini",
      endpoint: "https://generativelanguage.googleapis.com/v1beta",
      apiKey: "gm-imagen-key",
      modelId: "imagen-3.0-generate-002"
    },
    "allow_cloud"
  );
  const imgOut = await imagen.generate({ prompt: "red circle", size: "1024x1024" });
  expect(imgOut).toHaveLength(1);
  expect(calls[1]?.url).toBe("https://generativelanguage.googleapis.com/v1beta/openai/images/generations");
  expect(calls[1]?.body).toEqual({
    model: "imagen-3.0-generate-002",
    prompt: "red circle",
    n: 1,
    response_format: "b64_json"
  });

  // 3. xAI Grok & Together AI
  const xai = new OpenAIImageProvider(
    {
      provider: "xai",
      endpoint: "https://api.x.ai/v1",
      apiKey: "xai-key",
      modelId: "grok-2-image"
    },
    "allow_cloud"
  );
  await xai.generate({ prompt: "cyberpunk street", size: "1024x1024" });
  expect(calls[2]?.body).toEqual({
    model: "grok-2-image",
    prompt: "cyberpunk street",
    n: 1,
    response_format: "b64_json"
  });

  const together = new OpenAIImageProvider(
    {
      provider: "together",
      endpoint: "https://api.together.xyz/v1",
      apiKey: "tg-key",
      modelId: "black-forest-labs/FLUX.1-schnell"
    },
    "allow_cloud"
  );
  await together.generate({ prompt: "minimal poster", size: "1280x720" });
  expect(calls[3]?.body).toEqual({
    model: "black-forest-labs/FLUX.1-schnell",
    prompt: "minimal poster",
    n: 1,
    width: 1280,
    height: 720,
    response_format: "b64_json"
  });

  // 4. DashScope async submit -> RUNNING -> SUCCEEDED + download, and abort cancellation
  const dash = new DashScopeImageProvider(
    {
      provider: "qwen",
      endpoint: "https://dashscope.aliyuncs.com/api/v1",
      apiKey: "ds-key",
      modelId: "wanx2.1-t2i-turbo"
    },
    "allow_cloud",
    { pollIntervalMs: 5, maxPollAttempts: 5 }
  );
  const dsImgs = await dash.generate({ prompt: "ink mountain", size: "1024x1024", count: 1 });
  expect(dsImgs).toHaveLength(1);
  expect(calls[4]?.url).toBe("https://dashscope.aliyuncs.com/api/v1/services/aigc/text2image/image-synthesis");
  expect(calls[4]?.headers["X-DashScope-Async"]).toBe("enable");
  expect((calls[4]?.body?.["parameters"] as { size?: string })?.size).toBe("1024*1024");

  const abortCtrl = new AbortController();
  dashPollCount = -100;
  setTimeout(() => abortCtrl.abort(), 15);
  await expect(withLocale("en", () => dash.generate({ prompt: "cancel me" }, abortCtrl.signal))).rejects.toThrow(/aborted/i);
  await expect(withLocale("zh", () => dash.generate({ prompt: "cancel me" }, abortCtrl.signal))).rejects.toThrow("图片生成已中止");

  // 5. MiniMax Image
  const mm = new MiniMaxImageProvider(
    {
      provider: "minimax",
      endpoint: "https://api.minimaxi.com/v1",
      apiKey: "mm-key",
      modelId: "image-01"
    },
    "allow_cloud"
  );
  const mmImgs = await mm.generate({ prompt: "sunrise ocean", size: "1920x1080" });
  expect(mmImgs).toHaveLength(1);
  const mmCall = calls.find((c) => c.url === "https://api.minimaxi.com/v1/image_generation");
  expect(mmCall?.body?.["aspect_ratio"]).toBe("16:9");
  expect(mmCall?.body?.["response_format"]).toBe("base64");
  const requestError = () => mm.generate({ prompt: "trigger error" });
  await expect(withLocale("en", requestError)).rejects.toThrow("MiniMax Image API error (1004)");
  await expect(withLocale("zh", requestError)).rejects.toThrow("MiniMax 图片生成服务错误（1004）");

  // 6. Probe URL/header routing for DashScope & Gemini native
  const probeUrls: Array<{ url: string; headers: Record<string, string> }> = [];
  globalThis.fetch = (async (input: string | URL | Request, init?: RequestInit) => {
    const url = typeof input === "string" ? input : input.toString();
    probeUrls.push({ url, headers: (init?.headers ?? {}) as Record<string, string> });
    return new Response(JSON.stringify({ data: [] }), { status: 200 });
  }) as unknown as typeof fetch;

  const dsProbe = await modelRouter.testEndpoint({
    name: "通义万相",
    provider: "qwen",
    purpose: "image_generation",
    endpoint: "https://dashscope.aliyuncs.com/api/v1",
    apiKey: "ds-key",
    modelId: "wanx2.1-t2i-turbo"
  });
  expect((dsProbe.payload as { ok?: boolean }).ok).toBe(true);
  expect(probeUrls[0]?.url).toBe("https://dashscope.aliyuncs.com/compatible-mode/v1/models");

  const gmProbe = await modelRouter.testEndpoint({
    name: "Gemini Native",
    provider: "gemini",
    purpose: "image_generation",
    endpoint: "https://generativelanguage.googleapis.com/v1beta",
    apiKey: "gm-key",
    modelId: "gemini-2.5-flash-image"
  });
  expect((gmProbe.payload as { ok?: boolean }).ok).toBe(true);
  expect(probeUrls[1]?.url).toBe("https://generativelanguage.googleapis.com/v1beta/models");
  expect(probeUrls[1]?.headers["x-goog-api-key"]).toBe("gm-key");
});
