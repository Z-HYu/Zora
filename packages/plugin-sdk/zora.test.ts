import { expect, test } from "bun:test";
import { readFileSync } from "node:fs";
import { runInNewContext } from "node:vm";
import type { TaskEvent, ZoraPluginSDK } from "./zora";

function load() {
  const messages: any[] = [];
  let dispose!: () => void;
  const window = {
    ZoraBridge: { postMessage: (json: string) => messages.push(JSON.parse(json)) },
    addEventListener(name: string, listener: () => void) {
      if (name === "pagehide") dispose = listener;
    }
  } as unknown as { zora: ZoraPluginSDK; __zoraReceive: (message: object) => void };
  runInNewContext(readFileSync(new URL("./zora.js", import.meta.url), "utf8"), {window, setTimeout, clearTimeout});
  const receive = (packet: object) => window.__zoraReceive({version: 1, ...packet});
  return { sdk: window.zora, messages, receive, dispose };
}

const input = { text: "hello", target_language: "中文" } as const;
const request = { actionId: "translation.translate_selection", input } as const;

test("SDK waits for hello, correlates replies and only delivers ordered events for its own tasks", async () => {
  const { sdk, messages, receive } = load();
  const events: TaskEvent[] = [];
  const unsubscribe = sdk.agent.subscribe(e => events.push(e));
  const start = sdk.agent.startTask(request);
  expect(messages).toEqual([{ version: 1, request_id: "1", method: "hello", params: {} }]);
  receive({ request_id: "1", result: { workspaceId: "here" } });
  await Bun.sleep(0);
  expect(messages[1]).toMatchObject({ method: "agent.startTask", request_id: "2",
    params: { action_id: request.actionId, input } });
  receive({ request_id: "2", result: { taskId: "t" } });
  expect(await start).toEqual({ taskId: "t" });
  receive({ stream_id: "foreign", seq: 1, type: "agent.delta", text: "hidden" });
  for (let i = 0; i < 2; i++) receive({ stream_id: "t", seq: 1, type: "agent.delta", text: "你好" });
  expect(events.map(e => e.type)).toEqual(["agent.delta"]);
  const cancel = sdk.agent.cancel("t");
  await Bun.sleep(0);
  expect(messages[2].params).toEqual({task_id: "t"});
  receive({ request_id: "3", result: { cancelled: true } });
  await cancel;
  unsubscribe();
  receive({ stream_id: "t", seq: 2, type: "agent.cancelled" });
  expect(events).toHaveLength(1);
});

test("errors and page teardown reject pending SDK calls", async () => {
  const { sdk, receive, dispose } = load();
  receive({request_id: "1", result: {}});
  const a = sdk.agent.startTask(request);
  const b = sdk.agent.startTask(request);
  await Bun.sleep(0);
  receive({ request_id: "3", error: { code: "BUSY" } });
  await expect(b).rejects.toMatchObject({ code: "BUSY" });
  dispose();
  await expect(a).rejects.toMatchObject({ code: "HOST_DISCONNECTED" });
});
