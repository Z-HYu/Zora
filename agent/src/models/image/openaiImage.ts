import { fetchModel, readModelJson } from "../transport";
import { t } from "../../i18n/locale";
import { validateEndpointPrivacy } from "../networkPrivacy";
import type {
  GeneratedImage,
  ImageEndpointConfig,
  ImageGenerationRequest,
  ImageProvider
} from "./types";
import {
  assertNotAborted,
  decodeBase64Image,
  downloadImageUrl,
  parseSizeDimensions
} from "./utils";

function buildImagesUrl(endpoint: string): string {
  const base = endpoint.trim().replace(/\/+$/, "");
  if (base.endsWith("/images/generations")) return base;
  return `${base}/images/generations`;
}

export class OpenAIImageProvider implements ImageProvider {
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

    const count = Math.min(4, Math.max(1, request.count ?? 1));
    const size = request.size?.trim() || "1024x1024";
    const provider = this.config.provider.trim().toLowerCase();
    const endpointLower = this.config.endpoint.trim().toLowerCase();

    const isSiliconFlow =
      provider === "siliconflow" || endpointLower.includes("siliconflow");
    const isXai = provider === "xai" || endpointLower.includes("api.x.ai");
    const isTogether =
      provider === "together" || endpointLower.includes("together.xyz");
    const isZhipu = provider === "zhipu" || endpointLower.includes("bigmodel.cn");
    const isVolcengine =
      provider === "volcengine" || endpointLower.includes("volces.com");

    let body: Record<string, unknown>;
    if (isSiliconFlow) {
      body = {
        model: this.config.modelId,
        prompt: request.prompt,
        image_size: size,
        batch_size: count
      };
    } else if (isXai) {
      // xAI Grok image endpoint rejects `size` on `grok-2-image`; request `b64_json` directly.
      body = {
        model: this.config.modelId,
        prompt: request.prompt,
        n: count,
        response_format: "b64_json"
      };
    } else if (isTogether) {
      const dims = parseSizeDimensions(size);
      body = {
        model: this.config.modelId,
        prompt: request.prompt,
        n: count,
        width: dims.width,
        height: dims.height,
        response_format: "b64_json"
      };
    } else {
      body = {
        model: this.config.modelId,
        prompt: request.prompt,
        size
      };
      if (!isZhipu && (!isVolcengine || count > 1)) {
        body["n"] = count;
      }
      if (request.quality?.trim()) {
        body["quality"] = request.quality.trim();
      }
      // `dall-e-2`/`dall-e-3` accept `response_format: "b64_json"`, while `gpt-image-*` rejects it.
      if (/^dall-e-[23]\b/i.test(this.config.modelId)) {
        body["response_format"] = "b64_json";
      }
    }

    const headers: Record<string, string> = {
      "Content-Type": "application/json"
    };
    if (this.config.apiKey.trim()) {
      headers["Authorization"] = `Bearer ${this.config.apiKey.trim()}`;
    }

    let url = buildImagesUrl(this.config.endpoint);
    let payloadBody: string | FormData;
    if (request.referenceImages?.length) {
      if (!/^gpt-image-/i.test(this.config.modelId.trim())) {
        throw new Error(t("image.openai"));
      }
      url = url.replace(/\/images\/generations$/i, "/images/edits");
      const form = new FormData();
      for (const [key, value] of Object.entries(body)) form.append(key, String(value));
      for (const [index, ref] of request.referenceImages.entries()) {
        const file = new Blob([new Uint8Array(ref.bytes)], { type: ref.mime });
        form.append("image[]", file, "reference-" + (index + 1) + "." + ref.mime.split("/")[1]);
      }
      delete headers["Content-Type"]; // fetch supplies the multipart boundary.
      payloadBody = form;
    } else {
      payloadBody = JSON.stringify(body);
    }
    const response = await fetchModel(url, {
      method: "POST",
      headers,
      body: payloadBody,
      signal
    });

    if (!response.ok) {
      const errorText = await response.text().catch(() => "");
      throw new Error(
        t("image.http", t("image.api"), response.status, errorText.slice(0, 400) || response.statusText)
      );
    }

    const payload = (await readModelJson(response)) as {
      data?: Array<{
        b64_json?: string;
        url?: string;
        revised_prompt?: string;
      }>;
      images?: Array<{
        b64_json?: string;
        url?: string;
        revised_prompt?: string;
      }>;
    };

    const items = Array.isArray(payload?.data)
      ? payload.data
      : Array.isArray(payload?.images)
        ? payload.images
        : [];
    if (items.length === 0) {
      throw new Error(t("image.noData", t("image.api")));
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

      throw new Error(t("image.noPayload", t("image.api")));
    }

    return results;
  }
}
