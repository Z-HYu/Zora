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
  sizeToAspectRatio
} from "./utils";

function buildMiniMaxImageUrl(endpoint: string): string {
  let base = endpoint.trim().replace(/\/+$/, "");
  base = base.replace(/\/images\/generations$/i, "");
  if (base.endsWith("/image_generation")) return base;
  return `${base}/image_generation`;
}

export class MiniMaxImageProvider implements ImageProvider {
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

    if (request.referenceImages?.length) throw new Error(t("image.minimax"));
    const count = Math.min(4, Math.max(1, request.count ?? 1));
    const url = buildMiniMaxImageUrl(this.config.endpoint);
    const headers: Record<string, string> = {
      "Content-Type": "application/json"
    };
    if (this.config.apiKey.trim()) {
      headers["Authorization"] = `Bearer ${this.config.apiKey.trim()}`;
    }

    const response = await fetchModel(url, {
      method: "POST",
      headers,
      body: JSON.stringify({
        model: this.config.modelId.trim(),
        prompt: request.prompt,
        aspect_ratio: request.aspectRatio ?? sizeToAspectRatio(request.size),
        response_format: "base64",
        n: count
      }),
      signal
    });

    if (!response.ok) {
      const errorText = await response.text().catch(() => "");
      throw new Error(
        t("image.http", "MiniMax " + t("image.api"), response.status, errorText.slice(0, 400) || response.statusText)
      );
    }

    const payload = (await readModelJson(response)) as {
      base_resp?: { status_code?: number; status_msg?: string };
      data?: {
        image_base64?: string[];
        image_urls?: string[];
      };
    };

    const statusCode = payload.base_resp?.status_code;
    if (typeof statusCode === "number" && statusCode !== 0) {
      throw new Error(
        t("image.apiError", "MiniMax " + t("image.api"), statusCode, payload.base_resp?.status_msg || t("error.unknown"))
      );
    }

    const results: GeneratedImage[] = [];
    const b64List = payload.data?.image_base64;
    if (Array.isArray(b64List) && b64List.length > 0) {
      for (const b64 of b64List) {
        assertNotAborted(signal);
        if (typeof b64 === "string" && b64.trim()) {
          results.push(decodeBase64Image(b64, { fallbackMime: "image/jpeg" }));
        }
      }
    } else if (Array.isArray(payload.data?.image_urls)) {
      for (const imgUrl of payload.data.image_urls) {
        assertNotAborted(signal);
        if (typeof imgUrl === "string" && imgUrl.trim()) {
          results.push(
            await downloadImageUrl(imgUrl.trim(), {
              privacyMode: this.privacyMode,
              signal
            })
          );
        }
      }
    }

    if (results.length === 0) {
      throw new Error(t("image.noData", "MiniMax " + t("image.api")));
    }
    return results;
  }
}
