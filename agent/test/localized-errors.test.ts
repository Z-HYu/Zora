import { expect, spyOn, test } from "bun:test";
import { deniedOutcome, dispatchOutcome } from "../src/agent/execution/tool-outcome";
import { runStore, threadStore } from "../src/agent/run/store";
import { withLocale } from "../src/i18n/locale";
import { MockBackend } from "../src/models/mock";
import { OpenAICompatibleBackend } from "../src/models/openai";
import { runModelTest } from "../src/models/probe";
import { modelProperties, validateParameters } from "../src/models/registry";
import { readModelJson } from "../src/models/transport";
import { dispatchTool } from "../src/tools/dispatcher";

test("an explicit run locale covers unnamed attachments and the generated title", () => {
  const state = withLocale("zh", () => runStore.create({
    locale: "en",
    input: [{ type: "image" }, { type: "file" }, { type: "file", name: "原始名称.md" }]
  }));
  try {
    expect(state.messages.at(-1)?.attachments?.map(row => row.name)).toEqual(["Image", "File", "原始名称.md"]);
    expect(threadStore.get(state.threadId)?.title).toBe("Image");
  } finally {
    runStore.delete(state.id);
    threadStore.delete(state.threadId);
  }
  expect(() => withLocale("zh", () => runStore.require(state.id))).toThrow("找不到任务");
});

test("a schema created for a previous client never supplies the wrong validation language", () => {
  const schema = withLocale("en", () => modelProperties({
    modelId: "generic-image", purpose: "image_generation", endpoint: "https://example.invalid"
  }));
  expect(() => withLocale("zh", () => validateParameters(schema, { size: "invalid" }))).toThrow("宽x高");
  expect(() => withLocale("en", () => validateParameters({}, { size: "invalid" }))).toThrow("does not support parameter size");
});

test("provider connection failures preserve their diagnostics and protocol codes in both languages", async () => {
  const fetch = spyOn(globalThis, "fetch").mockRejectedValue(new TypeError("ECONNREFUSED"));
  try {
    for (const purpose of ["image_generation", "chat"]) {
      const probe = () => runModelTest({
        provider: "openai", modelId: "example", apiKey: "test", endpoint: "https://example.invalid", purpose
      });
      const zh = await withLocale("zh", probe);
      const en = await withLocale("en", probe);
      for (const [result, prefix] of [[zh, "无法连接模型服务"], [en, "Could not connect to the model service"]] as const) {
        expect(result.payload["ok"]).toBe(false);
        const error = result.payload["error"] as { code: string; message: string };
        expect(error.code).toBe("CONNECTIVITY_FAILED");
        expect(error.message).toContain(prefix);
        expect(error.message).toContain("ECONNREFUSED");
      }
    }
  } finally {
    fetch.mockRestore();
  }
  await expect(withLocale("zh", () => readModelJson(new Response("malformed")))).rejects.toThrow("响应格式无效");
  await expect(withLocale("en", () => readModelJson(new Response("malformed")))).rejects.toThrow("invalid response");
});

test("localized tool summaries retain wire reasons and the mock backend reads the structured status", async () => {
  const call = { id: "test", runId: "run", toolName: "file.read", input: {}, createdAt: Date.now() };
  const dispatch = await withLocale("zh", () => dispatchTool(call, { timeoutMs: 500 }));
  const failure = withLocale("zh", () => dispatchOutcome(call, dispatch));
  expect(failure.summary).toContain("错误：请为 path");
  const blocked = withLocale("en", () => deniedOutcome("kill_switch_engaged"));
  expect(blocked.reason).toBe("kill_switch_engaged");
  expect(blocked.summary).toContain("emergency stop");
  const reply = async (status: string, summary: string) => {
    const backend = new MockBackend();
    const content = `[tool_result name=file.read id=test status=${status}]\n${summary}`;
    let text = "";
    for await (const chunk of backend.generateStream({ model: backend.id, messages: [{ role: "user", content }] })) {
      text += chunk.text ?? "";
    }
    return text;
  };
  const zh = await withLocale("zh", () => reply("failed", failure.summary));
  expect(zh).toContain("工具执行未成功");
  expect(zh).not.toContain("tool_result");
  expect(await withLocale("en", () => reply("completed", "denied"))).toContain("Task completed");
});

test("a timed-out model probe keeps the code separate from the localized display message", async () => {
  const stream = spyOn(OpenAICompatibleBackend.prototype, "generateStream").mockImplementation(async function* () {
    yield { done: true, error: "TIMEOUT" };
  });
  try {
    const probe = () => runModelTest({
      provider: "openai", modelId: "example", apiKey: "test", endpoint: "https://example.invalid"
    });
    for (const [locale, text] of [["zh", "模型连接测试超时"], ["en", "model connection test timed out"]] as const) {
      const response = await withLocale(locale, probe);
      expect(response.payload).toMatchObject({
        ok: false, error: { code: "TIMEOUT", message: expect.stringContaining(text) }
      });
    }
  } finally {
    stream.mockRestore();
  }
});
