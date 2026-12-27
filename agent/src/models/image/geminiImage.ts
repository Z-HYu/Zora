import { fetchModel, readModelJson } from "../transport";
import { t } from "../../i18n/locale";
import { validateEndpointPrivacy } from "../networkPrivacy";
import type {
  GeneratedImage,
  ImageEndpointConfig,
  ImageGenerationRequest,
  ImageProvider
} from "./types";
import { assertNotAborted, decodeBase64Image, downloadImageUrl } from "./utils";
import { geminiAspectRatio, isOfficialGoogleHost } from "./geminiRatios";

function buildGeminiGenerateContentUrl(endpoint: string, modelId: string): string {
  let base = endpoint.trim().replace(/\/+$/, "");
  base = base.replace(/\/images\/generations$/i, "");
  base = base.replace(/\/openai$/i, "");
  base = base.replace(/\/models\/[^/]+(?::generateContent)?$/i, "");
  if (!/\/v1(?:beta)?$/i.test(base)) {
    base = `${base}/v1beta`;
  }
  return `${base}/models/${encodeURIComponent(modelId.trim())}:generateContent`;
}

function buildGoogleCompatImagesUrl(endpoint: string): string {
  let base = endpoint.trim().replace(/\/+$/, "");
  if (base.endsWith("/images/generations")) return base;
  if (isOfficialGoogleHost(base) && !/\/openai$/i.test(base)) {
    base = `${base}/openai`;
  }
  return `${base}/images/generations`;
}

export class GeminiImageProvider implements ImageProvider {
  constructor(
    private readonly config: ImageEndpointConfig,
    private readonly privacyMode: string = "local_only"
  ) {}

  async generate(
    request: ImageGenerationRequest,
    signal?: AbortSignal
  ): Promise<GeneratedImage[]> {
    assertNotAborted(signal);

    const privacy = validateEndpointPrivacy(this.config.endpoint, this.privacyMode);
    if (!privacy.allowed) {
      throw new Error(privacy.reason || t("image.endpointBlocked"));
    }

    const modelId = this.config.modelId.trim();
    const isGoogle = isOfficialGoogleHost(this.config.endpoint);
    const isImagen = /^imagen-/i.test(modelId);

    // Native Gemini multimodal image models (`gemini-*`) use `:generateContent` with `responseModalities`.
    if (isGoogle && !isImagen) {
      return this.generateNativeContent(request, modelId, signal);
    }

    if (request.referenceImages?.length) {
      throw new Error(t("image.gemini"));
    }
    return this.generateCompatImages(request, modelId, isGoogle, isImagen, signal);
  }

  private async generateNativeContent(
    request: ImageGenerationRequest,
    modelId: string,
    signal?: AbortSignal
  ): Promise<GeneratedImage[]> {
    const url = buildGeminiGenerateContentUrl(this.config.endpoint, modelId);
    const headers: Record<string, string> = {
      "Content-Type": "application/json"
    };
    if (this.config.apiKey.trim()) {
      headers["x-goog-api-key"] = this.config.apiKey.trim();
    }

    const aspectRatio = geminiAspectRatio(request.aspectRatio, request.size);
    const body = {
      contents: [
        {
          parts: [
            ...(request.referenceImages ?? []).map(ref => ({
              inlineData: { mimeType: ref.mime, data: Buffer.from(ref.bytes).toString("base64") }
            })),
            { text: request.prompt }
          ]
        }
      ],
      generationConfig: {
        responseModalities: ["TEXT", "IMAGE"],
        ...(aspectRatio ? { imageConfig: { aspectRatio } } : {})
      }
    };

    const response = await fetchModel(url, {
      method: "POST",
      headers,
      body: JSON.stringify(body),
      signal
    });

    if (!response.ok) {
      const errorText = await response.text().catch(() => "");
      throw new Error(
        t("image.http", "Gemini " + t("image.api"), response.status, errorText.slice(0, 400) || response.statusText)
      );
    }

    const payload = (await readModelJson(response)) as {
      candidates?: Array<{
        finishReason?: string;
        content?: {
          parts?: Array<{
            text?: string;
            inlineData?: { mimeType?: string; data?: string };
            inline_data?: { mime_type?: string; data?: string };
          }>;
        };
      }>;
    };

    const results: GeneratedImage[] = [];
    const fallbackTexts: string[] = [];
    const finishReasons: string[] = [];

    for (const candidate of payload.candidates ?? []) {
      if (candidate.finishReason) finishReasons.push(candidate.finishReason);
      const parts = candidate.content?.parts ?? [];
      const candidateText = parts
        .map((p) => (typeof p.text === "string" ? p.text.trim() : ""))
        .filter(Boolean)
        .join("\n");
      if (candidateText) fallbackTexts.push(candidateText);

      for (const part of parts) {
        assertNotAborted(signal);
        const inline = part.inlineData ?? part.inline_data;
        const data = inline?.data;
        if (typeof data === "string" && data.trim()) {
          const mime =
            (part.inlineData?.mimeType ?? part.inline_data?.mime_type) || "image/png";
          results.push(
            decodeBase64Image(data, {
              fallbackMime: mime,
              revisedPrompt: candidateText || undefined
            })
          );
        }
      }
    }

    if (results.length === 0) {
      const reason = finishReasons.length ? `finishReason=${finishReasons.join(",")}` : "";
      const note = fallbackTexts.length ? fallbackTexts.join(" | ").slice(0, 200) : "";
      const detail = [reason, note].filter(Boolean).join("; ") || t("image.noInline");
      throw new Error(t("image.geminiEmpty", detail));
    }

    return results;
  }

  private async generateCompatImages(
    request: ImageGenerationRequest,
    modelId: string,
    isGoogle: boolean,
    isImagen: boolean,
    signal?: AbortSignal
  ): Promise<GeneratedImage[]> {
    const count = Math.min(4, Math.max(1, request.count ?? 1));
    const url = buildGoogleCompatImagesUrl(this.config.endpoint);
    const headers: Record<string, string> = {
      "Content-Type": "application/json"
    };
    if (this.config.apiKey.trim()) {
      headers["Authorization"] = `Bearer ${this.config.apiKey.trim()}`;
    }

    // Google OpenAI-compat endpoint requires `response_format: "b64_json"` (no `url` hosting)
    // and rejects `size`/`quality` on `imagen-*`.
    const body: Record<string, unknown> = {
      model: modelId,
      prompt: request.prompt,
      n: count,
      response_format: "b64_json"
    };
    if (!isImagen && !isGoogle) {
      if (request.size?.trim()) body["size"] = request.size.trim();
      if (request.quality?.trim()) body["quality"] = request.quality.trim();
    }

    const response = await fetchModel(url, {
      method: "POST",
      headers,
      body: JSON.stringify(body),
      signal
    });

    if (!response.ok) {
      const errorText = await response.text().catch(() => "");
      throw new Error(
        t("image.http", "Gemini " + t("image.api"), response.status, errorText.slice(0, 400) || response.statusText)
      );
    }

    const payload = (await readModelJson(response)) as {
      data?: Array<{
        b64_json?: string;
        url?: string;
        revised_prompt?: string;
      }>;
    };
    const items = Array.isArray(payload?.data) ? payload.data : [];
    if (items.length === 0) {
      throw new Error(t("image.noData", "Gemini " + t("image.api")));
    }

    const results: GeneratedImage[] = [];
    for (const item of items) {
      assertNotAborted(signal);
      if (typeof item.b64_json === "string" && item.b64_json.trim()) {
        results.push(
          decodeBase64Image(item.b64_json, {
            fallbackMime: "image/png",
            revisedPrompt: item.revised_prompt
          })
        );
        continue;
      }
      if (typeof item.url === "string" && item.url.trim()) {
        results.push(
          await downloadImageUrl(item.url, {
            privacyMode: this.privacyMode,
            signal,
            revisedPrompt: item.revised_prompt
          })
        );
        continue;
      }
      throw new Error(t("image.noPayload", "Gemini " + t("image.api")));
    }

    return results;
  }
}
