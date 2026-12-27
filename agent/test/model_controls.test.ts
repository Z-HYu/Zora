import { expect, test } from "bun:test";
import { runModelTest } from "../src/models/probe";
import { GeminiImageProvider } from "../src/models/image";
import { geminiAspectRatio } from "../src/models/image/geminiRatios";

test("native Gemini maps a legacy portrait request to imageConfig.aspectRatio", async () => {
  const original = globalThis.fetch;
  let config: unknown;
  globalThis.fetch = (async (_url, init) => {
    config = JSON.parse(String(init?.body)).generationConfig;
    return Response.json({ candidates: [{ content: { parts: [{inlineData: {
      mimeType: "image/png", data: "aGVsbG8="
    }}] } }] });
  }) as typeof fetch;
  try {
    const provider = new GeminiImageProvider({
      provider: "gemini", endpoint: "https://generativelanguage.googleapis.com/v1beta",
      modelId: "gemini-2.5-flash-image", apiKey: ""
    }, "allow_cloud");
    await provider.generate({ prompt: "sunset", size: "1024x1792" });
    expect(config).toEqual({responseModalities: ["TEXT","IMAGE"], imageConfig: {aspectRatio: "9:16"}});
    expect(geminiAspectRatio("4:5")).toBe("4:5");
    expect(geminiAspectRatio(undefined, "1536x672")).toBe("21:9");
    expect(() => geminiAspectRatio("7:11")).toThrow("aspectRatio");
  } finally { globalThis.fetch = original; }
});

for (const result of ["verified", "reasoning_still_observed", "inconclusive_baseline", "empty_response"]) {
  test("DeepSeek paired thinking probe: " + result, async () => {
    const original = globalThis.fetch;
    const switches: string[] = [];
    globalThis.fetch = (async (_url, init) => {
      const body = JSON.parse(String(init?.body));
      const mode = body.thinking?.type;
      if (mode) switches.push(mode);
      const reasoning = result === "reasoning_still_observed" ||
        (mode === "enabled" && result !== "inconclusive_baseline");
      const delta = {
        content: mode === "disabled" && result === "empty_response" ? "" : "391",
        ...(reasoning ? {reasoning_content: "observed"} : {})
      };
      return new Response("data: " + JSON.stringify({ choices: [{delta}] }) + "\n\ndata: [DONE]\n\n");
    }) as typeof fetch;
    try {
      const response = await runModelTest({
        provider: "deepseek", endpoint: "https://api.deepseek.com/v1",
        modelId: "deepseek-v4-flash", apiKey: "test"
      });
      expect(switches).toEqual(["enabled", "disabled"]);
      expect(response.payload).toMatchObject({
        ok: true, capability: { supports_disable_thinking: result === "verified" },
        checks: {disable_thinking: {detail: result}}
      });
    } finally { globalThis.fetch = original; }
  });
}
