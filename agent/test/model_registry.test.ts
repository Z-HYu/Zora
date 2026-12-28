import { afterEach, expect, test } from "bun:test";
import { EventBus } from "../src/events/bus";
import { AgentRunner } from "../src/agent/runner";
import { runRepository } from "../src/database/repository";
import type { ZoraEvent } from "../src/events/protocol";
import { imageLayoutForRequest, imageToolSchema, requestedImageSize, resolveImageParameters } from "../src/models/parameterResolver";
import { modelRouter } from "../src/models/router";
import { toolRegistry } from "../src/tools/registry";

const google = { name: "test", modelId: "gemini-2.5-flash-image", provider: "gemini",
  endpoint: "https://generativelanguage.googleapis.com/v1beta", apiKey: "demo-key", purpose: "image_generation" };
const gpt = { ...google, modelId: "gpt-image-1", provider: "openai", endpoint: "https://api.openai.com/v1" };
const chat = { ...google, purpose: "chat", provider: "deepseek",
  endpoint: "https://api.deepseek.com/v1", modelId: "deepseek-v4-flash" };
const original = globalThis.fetch;
const created: string[] = [];
const runs: string[] = [];
afterEach(() => {
  globalThis.fetch = original;
  while (created.length) modelRouter.deleteEndpoint(created.pop()!);
  while (runs.length) runRepository.deleteRun(runs.pop()!);
});

test("registry describes actual requested options per transport", () => {
  expect(Object.keys(imageToolSchema(google).properties)).toEqual(["prompt", "aspectRatio"]);
  expect(Object.keys(imageToolSchema(gpt).properties)).toEqual(["prompt", "size", "quality", "count"]);
  expect(imageToolSchema({ ...google, endpoint: "https://example.org/v1" }).properties)
    .not.toHaveProperty("aspectRatio");
  const legacy = { size: "1024x1792", quality: "high", count: 1 };
  const plan = resolveImageParameters(google, legacy);
  const actual = { width: 768, height: 1344, count: 1 };
  expect(plan.trace(actual)).toEqual({ requested: legacy, resolved: { aspectRatio: "9:16" },
    actual, warnings: ["SIZE_MAPPED_TO_ASPECT_RATIO", "QUALITY_UNSUPPORTED"] });
  expect(plan.trace({width:1024,height:1024,count:1}).warnings).toContain("OUTPUT_SIZE_MISMATCH");
  expect(imageLayoutForRequest({ ...google, parameters: { aspectRatio: "4:5" } }, {prompt:"sky"}))
    .toEqual({ width: 896, height: 1152, aspect_ratio: "4:5", count: 1 });
  expect(imageLayoutForRequest(gpt, {prompt:"sky", count:3, size:"1536x1024"}))
    .toEqual({width:1536,height:1024,count:3});
  expect(imageLayoutForRequest(google, {prompt:"sky", aspectRatio:"5:8"})).toBeUndefined();
  expect(requestedImageSize("请画一幅 1024×1792 的海报")).toEqual("1024x1792");
  expect(() => resolveImageParameters(google, {}, "1024x1792")).toThrow("768x1344");
  expect(resolveImageParameters(google, {}, "768x1344").resolved).toEqual({aspectRatio:"9:16"});
  for (const options of [{ aspectRatio: "3:7" }, { count: 2 }, { extra: true }, {size: 3}]) {
    expect(() => resolveImageParameters(google, options)).toThrow();
  }
  for (const options of [{ quality: "hd" }, { count: 5 }, { count: 1.5 }, { count: "2" }]) {
    expect(() => resolveImageParameters(gpt, options)).toThrow();
  }
});

test("settings probe, add, update and activation use the same validated schema and persisted defaults", async () => {
  globalThis.fetch = (async () => Response.json({data:[]})) as unknown as typeof fetch;
  const probe = await modelRouter.testEndpoint(google);
  const probeId = String(probe.payload["probe_id"]);
  expect(probe.payload).toMatchObject({capability:{parameter_schema:{
    properties:{aspectRatio:{default:"1:1",resolutions:{"9:16":"768x1344"}}}
  }}});
  const bad = modelRouter.addEndpoint({...google,probeId,parameters:{quality:"high"}});
  expect(bad).toMatchObject({ok:false,code:"INVALID_MODEL_PARAMETERS"});
  const added = modelRouter.addEndpoint({...google,probeId,parameters:{aspectRatio:"3:4"}});
  if (!added.ok) throw new Error(added.message);
  created.push(added.id);
  const image = toolRegistry.getTool("image_generate")!;
  expect(image.inputSchema.properties.aspectRatio.default).toBe("3:4");
  const update = modelRouter.updateEndpoint({...google,id:added.id,probeId,parameters:{aspectRatio:"9:16"}});
  expect(update.ok).toBe(true);
  const endpoint = modelRouter.getActiveImageEndpoint()!;
  expect(resolveImageParameters(endpoint, {}).resolved).toEqual({aspectRatio:"9:16"});
  expect(resolveImageParameters(endpoint, {aspectRatio:"4:5"}).resolved).toEqual({aspectRatio:"4:5"});
  const meta = modelRouter.getBackendMetadataList().find(row => row.id === added.id);
  expect(meta.parameters).toEqual({aspectRatio:"9:16"});
  expect(JSON.stringify(meta)).not.toContain(google.apiKey);
  const other = await modelRouter.testEndpoint(gpt);
  const second = modelRouter.addEndpoint({...gpt,probeId:String(other.payload["probe_id"])});
  if (!second.ok) throw new Error(second.message);
  created.push(second.id);
  expect(image.inputSchema.properties.quality.enum).toContain("high");
  expect(image.inputSchema.properties.aspectRatio).toBeUndefined();
  modelRouter.activateEndpoint(added.id);
  expect(image.inputSchema.properties.aspectRatio.default).toBe("9:16");
});

test("multi-step generation keeps legacy tool arguments, model spans and actual output dimensions", async () => {
  const requests: Record<string, unknown>[] = [];
  const events = new EventBus();
  const history: ZoraEvent[] = [];
  events.subscribe(event => { history.push(event); });
  const legacy = { prompt: "mountain", size: "1024x1792", quality: "high", count: 1 };
  const envelope = "<<<tool_call>>>\n" + JSON.stringify({ name: "image_generate", input: legacy }) + "\n<<<end>>>";
  let probing = true;
  globalThis.fetch = (async (url, init) => {
    if (init?.method === "GET") return Response.json({ models: [] });
    const body = JSON.parse(String(init?.body));
    if (!probing) requests.push(body);
    if (String(url).endsWith(":generateContent")) {
      // Deliberately return a square fixture. The trace must not report the
      // requested portrait dimensions as the actual output.
      return Response.json({ candidates: [{ content: { parts: [{ inlineData: {
        mimeType: "image/png",
        data: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
      } }] } }] });
    }
    const delta = {
      content: probing ? "391" : requests.length === 1
        ? JSON.stringify({ intent: "execution", complexity: "complex", tools: ["image_generate"] })
        : requests.length === 2 ? envelope : "图片已生成",
      ...(body.thinking?.type === "enabled" ? { reasoning_content: "observed" } : {})
    };
    return new Response("data: " + JSON.stringify({ choices: [{ delta }] }) + "\n\ndata: [DONE]\n\n");
  }) as typeof fetch;
  for (const config of [{ ...chat, parameters: { thinking: "off" } }, google]) {
    const probe = await modelRouter.testEndpoint(config);
    const added = modelRouter.addEndpoint({ ...config, probeId: String(probe.payload["probe_id"]) });
    if (!added.ok) throw new Error(added.message);
    created.push(added.id);
  }
  probing = false;
  const runner = new AgentRunner({ events });
  const state = runner.createRun({
    privacyMode: "allow_cloud", modelId: created[0],
    input: [{ type: "text", text: "生成一张竖版山水图片，然后总结生成结果" }]
  });
  runs.push(state.id);
  await runner.startRun(state.id);
  expect(state.status).toBe("completed");
  expect(requests).toHaveLength(4);
  expect(requests[0]?.["thinking"]).toEqual({ type: "disabled" });
  expect(requests[3]?.["thinking"]).toEqual({ type: "disabled" });
  expect(JSON.stringify(requests[1]?.["messages"])).toContain("768x1344");
  expect(requests[2]?.["generationConfig"]).toMatchObject({ imageConfig: { aspectRatio: "9:16" } });
  expect(history.filter(e => e.type.startsWith("reasoning."))).toHaveLength(0);
  const requested = history.find(e => e.type === "tool.requested")!;
  expect(requested.payload).toMatchObject({ tool_name: "image_generate", preview: legacy,
    image_layout: { width: 768, height: 1344, aspect_ratio: "9:16", count: 1 } });
  expect(requested.seq).toBeLessThan(history.find(e => e.type === "tool.started")!.seq);
  const models = history.filter(e => e.type === "model.completed" && e.payload.purpose !== "routing");
  expect(history.filter(e => e.type === "model.completed" && e.payload.purpose === "routing")).toHaveLength(1);
  expect(models).toHaveLength(2);
  for (const call of models) {
    expect(call.payload).toMatchObject({ parameters: {
      requested: { thinking: "off" }, resolved: { thinking: { type: "disabled" } },
      actual: { reasoningObserved: false }
    } });
  }
  expect(history.find(e => e.type === "tool.completed")?.payload).toMatchObject({
    result: { parameters: {
      requested: { size: "1024x1792", quality: "high" },
      resolved: { aspectRatio: "9:16" },
      actual: { width: 1, height: 1, count: 1 },
      warnings: ["SIZE_MAPPED_TO_ASPECT_RATIO", "QUALITY_UNSUPPORTED", "OUTPUT_SIZE_MISMATCH"]
    } }
  });
  expect(JSON.stringify(requests[3]?.["messages"])).toContain("OUTPUT_SIZE_MISMATCH");
});

test("a saved DeepSeek preference reaches both the wire and the model span without credentials", async () => {
  const bodies: Record<string, unknown>[] = [];
  globalThis.fetch = (async (_url, init) => {
    const body = JSON.parse(String(init?.body));
    bodies.push(body);
    const content = body.messages?.[0]?.content?.includes("Classify the user")
      ? JSON.stringify({ intent: "conversation", complexity: "simple" }) : "ok";
    const delta = { content, ...(body.thinking?.type === "enabled" ? {reasoning_content:"summary"} : {}) };
    return new Response("data: " + JSON.stringify({choices:[{delta}]}) + "\n\ndata: [DONE]\n\n");
  }) as typeof fetch;
  const probe = await modelRouter.testEndpoint(chat);
  const probeId = String(probe.payload["probe_id"]);
  expect(modelRouter.addEndpoint({...chat,probeId,parameters:{reasoningEffort:"medium"}})).toMatchObject({ok:false});
  const added = modelRouter.addEndpoint({...chat,probeId,parameters:{thinking:"on",reasoningEffort:"max"}});
  if (!added.ok) throw new Error(added.message);
  created.push(added.id);
  const events = new EventBus();
  const spans: unknown[] = [];
  events.subscribe(e => { if (e.type === "model.completed") spans.push(e.payload); });
  const runner = new AgentRunner({events});
  for (const mode of ["on", "off"]) {
    if (mode === "off") {
      expect(modelRouter.updateEndpoint({...chat,id:added.id,probeId,
        parameters:{thinking:"off",reasoningEffort:"max"}}).ok).toBe(true);
    }
    const state = runner.createRun({privacyMode:"allow_cloud",modelId:added.id,input:[{type:"text",text:"hi"}]});
    runs.push(state.id);
    await runner.startRun(state.id);
    expect(state.status).toBe("completed");
    const type = mode === "on" ? "enabled" : "disabled";
    expect(bodies.at(-1)?.["thinking"]).toEqual({type});
    expect(bodies.at(-1)?.["reasoning_effort"]).toBe(mode === "on" ? "max" : undefined);
    expect(spans.at(-1)).toMatchObject({parameters:{
      requested:{thinking:mode},resolved:{thinking:{type}},actual:{reasoningObserved:mode==="on"}
    }});
    expect(JSON.stringify(spans)).not.toContain(chat.apiKey);
  }
});
