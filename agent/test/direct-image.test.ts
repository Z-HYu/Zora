import { afterEach, beforeEach, expect, spyOn, test } from "bun:test";
import { writeFileSync } from "node:fs";
import { join } from "node:path";
import { pathToFileURL } from "node:url";
import { AgentRunner } from "../src/agent/runner";
import { EventBus } from "../src/events/bus";
import { runStore, threadStore } from "../src/agent/run/store";
import { contextBuilder } from "../src/agent/context/context-builder";
import { isDirectImageRequest } from "../src/agent/handlers/direct-image";
import { ContentPartSchema, type ContentPart, type ZoraEvent } from "../src/events/protocol";
import { modelRouter } from "../src/models/router";
import { DashScopeImageProvider, OpenAIImageProvider } from "../src/models/image";

const png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=";
const other = "iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAYAAADED76LAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==";
const google = {
  endpoint: "https://generativelanguage.googleapis.com/v1beta", modelId: "gemini-2.5-flash-image",
  apiKey: "test", provider: "gemini", purpose: "image_generation" as const
};
const original = globalThis.fetch;
const threads = new Set<string>();
const files = [png, other].map((base64, index) => {
  const path = join(process.env["ZORA_WORKSPACE"]!, "reference-" + index + ".png");
  writeFileSync(path, Buffer.from(base64, "base64"));
  return path;
});
const attachments: ContentPart[] = [
  {type:"image", path: files[0], name: "private-one.png"},
  {type:"file", uri: pathToFileURL(files[1]!).href, name: "private-two.png", mime:"image/png"}
];
const refs = [png, other].map(value => ({ mime: "image/png", bytes: Buffer.from(value, "base64") }));

function setup() {
  const bus = new EventBus();
  const events: ZoraEvent[] = [];
  bus.subscribe(e => { events.push(e); });
  const runner = new AgentRunner({events: bus});
  const endpoint = spyOn(modelRouter, "getActiveImageEndpoint").mockReturnValue(google);
  const chat = spyOn(modelRouter, "getBackend").mockImplementation(() => { throw new Error("chat must not run"); });
  const requests: { url: string; body: any }[] = [];
  globalThis.fetch = (async (url, init) => {
    requests.push({url: String(url), body: JSON.parse(String(init?.body))});
    return Response.json({ candidates: [{ content: { parts: [{inlineData:{mimeType:"image/png",data:png}}] } }] });
  }) as typeof fetch;
  return {events, runner, requests, endpoint, chat};
}

let env: ReturnType<typeof setup>;
beforeEach(() => { env = setup(); });
afterEach(() => {
  env.chat.mockRestore();
  env.endpoint.mockRestore();
  globalThis.fetch = original;
  for (const id of threads) env.runner.deleteThread(id);
  threads.clear();
});

async function send(input: ContentPart[], options: Partial<Parameters<AgentRunner["createRun"]>[0]> = {}) {
  const state = env.runner.createRun({input, privacyMode: "allow_cloud", ...options});
  threads.add(state.threadId);
  await env.runner.startRun(state.id);
  expect(state.counters.modelCalls).toBe(0);
  expect(env.chat).not.toHaveBeenCalled();
  return state;
}

function expectRenderAndPrivateHistory(
  state: ReturnType<AgentRunner["createRun"]>, prompt: string, source: "explicit" | "model"
) {
  expect(env.requests).toHaveLength(1);
  expect(env.requests[0]?.url).toEndWith(":generateContent");
  expect(env.requests[0]?.body.contents[0].parts).toEqual([
    {inlineData:{mimeType:"image/png",data:png}},
    {inlineData:{mimeType:"image/png",data:other}},
    {text:prompt}
  ]);
  expect(JSON.stringify(env.events)).not.toContain(other);
  expect(env.events.find(e=>e.type === "tool.completed")?.payload).toMatchObject({result:{referenceCount:2, prompt}});
  expect(env.events.at(-1)?.type).toBe("run.completed");
  env.chat.mockRestore();
  runStore.delete(state.id);
  const userRow = threadStore.messages(state.threadId).messages.find(row => row.role === "user")!;
  const metadata = JSON.parse(userRow.contentJson)[0].metadata;
  expect(metadata.direct_image).toBe(source === "explicit" ? true : undefined);
  expect(metadata.model_image).toBe(source === "model" ? true : undefined);
  const next = env.runner.createRun({ threadId: state.threadId, input: [{ type: "text", text: "你好" }] });
  const restored = next.messages.find(message => message.runId === state.id && message.role === "user");
  expect(restored?.directImage).toBe(true);
  expect(restored?.attachments).toHaveLength(2);
  const history = JSON.stringify(contextBuilder.build(next).messages);
  for (const line of prompt.trim().split("\n")) expect(history).not.toContain(line);
  expect(history).not.toContain(other);
  expect(history).not.toContain("private-one");
}

test("direct mode sends one unmodified prompt and ordered reference bytes, without chat before or after", async () => {
  const prompt = "  图二的色彩 + 图一的构图\nkeep this exact prompt  ";
  const part = ContentPartSchema.parse({ type: "text", intent: "image.generate", text: prompt });
  const state = await send([part, ...attachments], {budgets: { maxModelCalls: 0 }});
  expect(state.status).toBe("completed");
  expect(env.events.find(e => e.type === "message.started")?.payload).toMatchObject({
    role: "user", direct_image: true, privacy_mode: "allow_cloud"
  });
  expect(env.events.some(e => e.type.startsWith("model."))).toBe(false);
  expect(env.events.find(e => e.type === "step.finished")?.payload).toMatchObject({
    source: "explicit", route_model_calls: 0, tool_names: ["image_generate"]
  });
  expectRenderAndPrivateHistory(state, prompt, "explicit");
});

test("a model-selected image turn routes once without sending reference bytes to chat", async () => {
  const prompt = "你好，参考这两张图生成一张海报";
  const requests: string[] = [];
  env.chat.mockReturnValue({
    id: "scripted", name: "image-route", type: "openai-compatible",
    async *generateStream(request) {
      requests.push(JSON.stringify(request.messages));
      yield { text: JSON.stringify({ intent: "execution", complexity: "simple", tool: "image_generate" }), done: true };
    }
  });
  const state = env.runner.createRun({
    input: [{ type: "text", text: prompt }, ...attachments],
    privacyMode: "allow_cloud",
    budgets: { maxModelCalls: 1 }
  });
  threads.add(state.threadId);
  await env.runner.startRun(state.id);
  expect(state.status).toBe("completed");
  expect(state.counters.modelCalls).toBe(1);
  expect(requests).toHaveLength(1);
  expect(requests[0]).toContain(prompt);
  expect(requests[0]).not.toContain(other);
  expect(requests[0]).not.toContain("private-one");
  const routes = env.events.filter(e => e.type === "step.finished" && e.payload.step_name === "task_route");
  expect(routes).toHaveLength(1);
  expect(routes[0]?.payload).toMatchObject({
    source: "model", route_model_calls: 1, tool_names: ["image_generate"]
  });
  expectRenderAndPrivateHistory(state, prompt, "model");
});

test("explicit image commands use only this turn's attachments and preserve ratio", async () => {
  const initial = await send([{type:"text",text:"image.generate: 参考这两张图生成一张海报"}, ...attachments]);
  expect(initial.status).toBe("completed");
  const prompt = "生图：生成一张竖版山水图片";
  const next = await send([{type:"text",text:prompt}], {threadId:initial.threadId});
  expect(next.status).toBe("completed");
  expect(env.requests).toHaveLength(2);
  expect(env.requests[1]?.body.contents[0].parts).toEqual([{text:prompt}]);
  expect(env.requests[1]?.body.generationConfig.imageConfig.aspectRatio).toBe("9:16");
});

test("missing files, too many references, remote paths, unsupported endpoints and privacy fail closed", async () => {
  const text = {type:"text",text:"生成图片：山脉"} as const;
  for (const input of [
    [text, ...attachments, {type:"image" as const,path:"/missing/image.png"}],
    [text, ...attachments, ...attachments, ...attachments],
    [text, {type:"file" as const,path:"/test.md"}],
  ]) expect((await send(input)).status).toBe("failed");
  expect((await send([text,...attachments], {privacyMode:"local_only"})).status).toBe("failed");
  expect((await send([text,...attachments], {remote:true})).status).toBe("failed");
  expect((await send([text,...attachments], {browser:true})).status).toBe("failed");
  env.endpoint.mockReturnValue({...google,modelId:"imagen-4.0-generate-001"});
  expect((await send([text,...attachments])).status).toBe("failed");
  env.endpoint.mockReturnValue(null);
  expect((await send([text])).status).toBe("failed");
  expect(env.requests).toHaveLength(0);
});

test("free-form image requests, edits and questions all require model routing", () => {
  for (const content of ["画一只猫", "帮我生成一张海报", "draw a cyberpunk poster", "重绘这张图", "参考这两张图生成一张海报",
    "帮我分析这张图", "帮我生成一份海报提示词", "如何生成图片？", "你能生成图片吗",
    "参考这两张图，比较区别", "生成图片任务怎么配置", "生成一张销售报表", "修改文案", "生成流程图的 Mermaid 代码"]) {
    const message = { role: "user", content, id: "u", createdAt: 0 } as const;
    const text = { type: "text", text: content } as const;
    expect(isDirectImageRequest(message, [text])).toBe(false);
    expect(isDirectImageRequest({ ...message, attachments: [{ kind: "image", name: "x.png" }] }, [text, ...attachments])).toBe(false);
  }
});

test("GPT Image uses multipart edits with each file and unmodified prompt", async () => {
  const provider = new OpenAIImageProvider({...google,provider:"openai",endpoint:"https://api.openai.com/v1/images/generations",modelId:"gpt-image-1"}, "allow_cloud");
  globalThis.fetch = (async (url, init) => {
    expect(String(url)).toBe("https://api.openai.com/v1/images/edits");
    expect(new Headers(init?.headers).has("content-type")).toBe(false);
    const form = init?.body as FormData;
    expect(form.get("prompt")).toBe("  sky  ");
    const images = form.getAll("image[]") as File[];
    expect(await Promise.all(images.map(async file => Buffer.from(await file.arrayBuffer()).toString("base64")))).toEqual([png,other]);
    return Response.json({data:[{b64_json:png}]});
  }) as typeof fetch;
  expect(await provider.generate({prompt:"  sky  ",referenceImages:refs})).toHaveLength(1);
});

test("DashScope encodes ordered Qwen edit inputs and downloads the output", async () => {
  const provider = new DashScopeImageProvider({...google,provider:"qwen",endpoint:"https://dashscope.aliyuncs.com/compatible-mode/v1",modelId:"qwen-image-edit-plus"}, "allow_cloud");
  globalThis.fetch = (async (url, init) => {
    if (String(url) === "https://example.org/output.png") return new Response(Buffer.from(png,"base64"));
    expect(String(url)).toEndWith("/multimodal-generation/generation");
    const body = JSON.parse(String(init?.body));
    expect(body.parameters.prompt_extend).toBe(false);
    expect(body.input.messages[0].content).toEqual([{image:"data:image/png;base64,"+png},{image:"data:image/png;base64,"+other},{text:"sky"}]);
    return Response.json({output:{choices:[{message:{content:[{image:"https://example.org/output.png"}]}}]}});
  }) as typeof fetch;
  expect(await provider.generate({prompt:"sky",referenceImages:refs})).toHaveLength(1);
});

test("pausing before image dispatch resumes once with the same attachments", async () => {
  const events = new EventBus();
  const runner = new AgentRunner({events});
  const state = runner.createRun({input:[{type:"text",intent:"image.generate",text:"重绘这张图"}, ...attachments],privacyMode:"allow_cloud"});
  threads.add(state.threadId);
  events.subscribe(e => {
    if (e.type === "tool.requested") runner.pauseRun(state.id);
  });
  await runner.startRun(state.id);
  expect(state.status).toBe("paused");
  expect(env.requests).toHaveLength(0);
  await runner.resumeRun(state.id);
  expect(state.status).toBe("completed");
  expect(env.chat).not.toHaveBeenCalled();
  expect(env.requests).toHaveLength(1);
  expect(env.requests[0]?.body.contents[0].parts).toHaveLength(3);
});

test("a rejected reference request cannot retry with text only or chat", async () => {
  let calls = 0;
  globalThis.fetch = (async () => {
    calls++;
    return new Response("unsupported input", {status: 400});
  }) as unknown as typeof fetch;
  const state = await send([{type:"text", intent:"image.generate", text:"融合这两张图"}, ...attachments]);
  expect(state.status).toBe("failed");
  expect(calls).toBe(1);
  expect(env.events.at(-1)?.type).toBe("run.failed");
});
