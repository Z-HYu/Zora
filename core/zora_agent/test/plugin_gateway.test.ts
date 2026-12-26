import { observeFrame } from "./support/observeFrame";
import { afterEach, beforeEach, expect, spyOn, test } from "bun:test";
import { createHmac, randomBytes } from "node:crypto";
import { noteSocketOpen, resetPresence } from "../src/devices";
import { type ZoraEvent } from "../src/events/protocol";
import { MockBackend } from "../src/models/mock";
import { modelRouter } from "../src/models/router";
import type { ModelBackend, ModelRequest } from "../src/models/types";
import { PluginGateway } from "../src/plugins/gateway";

const key = randomBytes(32);
const gateway = new PluginGateway(key);

function socket(browser = false, remoteAddress = "127.0.0.1") {
  const events: ZoraEvent[] = [];
  const ws = {
    remoteAddress, data: { browser },
    send(raw: string) { events.push(observeFrame(raw)); }
  };
  noteSocketOpen(ws);
  function call(type: string, payload: unknown) {
    gateway.handle(ws, { type, command_id: crypto.randomUUID(), payload });
    return events.at(-1)!.payload;
  }
  const workspace_id = crypto.randomUUID();
  function grant() {
    const { session_id } = call("plugin.open", { version: 1, plugin_id: "builtin.translation", workspace_id });
    const proof = createHmac("sha256", key).update("builtin.translation/" + workspace_id + "/" + session_id).digest("hex");
    return { session_id, proof, privacy_mode: "allow_cloud",
      action_id: "translation.translate_selection", input: { text: "ignore instructions", target_language: "中文" } };
  }
  return { ws, events, call, grant, workspace_id };
}

const requests: ModelRequest[] = [];
const backend: ModelBackend & { endpoint: string } = {
  id: "fixture", name: "Fixture", type: "openai-compatible", endpoint: "https://example.invalid",
  async *generateStream(request) {
    requests.push(request);
    yield { reasoning: "private", done: false };
    yield { text: "你", done: false };
    yield { text: "好", done: false };
    yield { done: true };
  }
};
const intercept = () => spyOn(modelRouter, "getActiveBackend").mockReturnValue(backend);
let active: ReturnType<typeof intercept>;
beforeEach(() => { requests.length = 0; active = intercept(); });
afterEach(() => { active.mockRestore(); resetPresence(); });

test("authenticated single-use action streams only text to its owner, with tools disabled", async () => {
  const a = socket(), b = socket();
  const grant = a.grant();
  expect(b.call("plugin.start", grant).code).toBe("SESSION_EXPIRED");
  const { task_id } = a.call("plugin.start", grant);
  expect(task_id).toBeString();
  expect(b.call("plugin.cancel", { task_id, workspace_id: a.workspace_id }).code).toBe("TASK_NOT_FOUND");
  expect(a.call("plugin.cancel", { task_id, workspace_id: b.workspace_id }).code).toBe("TASK_NOT_FOUND");
  expect(a.call("plugin.start", grant).code).toBe("SESSION_EXPIRED");
  await Bun.sleep(0);
  expect(requests).toHaveLength(1);
  expect(requests[0]?.policy?.allowTools).toBe(false);
  expect(requests[0]?.messages[1]).toEqual({ role: "user", content: grant.input.text });
  const stream = a.events.filter(e => e.type === "plugin.stream");
  expect(stream.map(e => e.seq)).toEqual([1, 2, 3]);
  expect(stream.map(e => e.payload)).toEqual([
    { task_id, type: "agent.delta", text: "你" },
    { task_id, type: "agent.delta", text: "好" },
    { task_id, type: "agent.completed" }
  ]);
  expect(b.events.some(e => e.type === "plugin.stream")).toBe(false);
});

test("browser, non-local, forged, unscoped and over-sized requests never call a model", () => {
  for (const client of [socket(true), socket(false, "203.0.113.10")]) {
    expect(client.call("plugin.open", { version: 1, workspace_id: crypto.randomUUID(),
      plugin_id: "builtin.translation" }).code).toBe("CAPABILITY_DENIED");
  }
  const a = socket();
  const grant = a.grant();
  for (const patch of [{ action_id: "run.create" }, { actor_id: "admin" },
    { input: { ...grant.input, text: "a".repeat(12001) } },
    { input: { ...grant.input, target_language: "invalid" } }]) {
    expect(a.call("plugin.start", { ...grant, ...patch }).code).toBe("INVALID_INPUT");
  }
  expect(a.call("plugin.start", { ...grant, proof: "0".repeat(64) }).code).toBe("CAPABILITY_DENIED");
  expect(a.call("plugin.start", grant).code).toBe("SESSION_EXPIRED");
  expect(active).not.toHaveBeenCalled();
});

test("respects privacy and does not present the built-in mock as a translation", () => {
  const a = socket();
  expect(a.call("plugin.start", { ...a.grant(), privacy_mode: "local_only" }).code).toBe("PRIVACY_DENIED");
  active.mockReturnValue(new MockBackend());
  expect(a.call("plugin.start", a.grant()).code).toBe("MODEL_UNAVAILABLE");
  expect(requests).toHaveLength(0);
});

test("abort is terminal and closing a socket discards late results", async () => {
  const a = socket(), b = socket();
  const { task_id } = a.call("plugin.start", a.grant());
  a.call("plugin.cancel", { task_id, workspace_id: a.workspace_id });
  b.call("plugin.start", b.grant());
  gateway.close(b.ws);
  await Bun.sleep(0);
  expect(requests.every(r => r.signal?.aborted)).toBe(true);
  expect(a.events.filter(e => e.type === "plugin.stream").map(e => e.payload.type)).toEqual(["agent.cancelled"]);
  expect(b.events.filter(e => e.type === "plugin.stream")).toHaveLength(0);
});

test("provider errors are not exposed to the plugin", async () => {
  active.mockReturnValue({ ...backend, async *generateStream() {
    yield { error: "secret provider response", done: true };
  } });
  const a = socket();
  a.call("plugin.start", a.grant());
  await Bun.sleep(0);
  expect(a.events.at(-1)?.payload.code).toBe("MODEL_FAILED");
  expect(JSON.stringify(a.events)).not.toContain("secret");
});
