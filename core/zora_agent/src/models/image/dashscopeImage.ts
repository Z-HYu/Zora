import { validateEndpointPrivacy } from "../networkPrivacy";
import type {
  GeneratedImage,
  ImageEndpointConfig,
  ImageGenerationRequest,
  ImageProvider
} from "./types";
import {
  abortableSleep,
  assertNotAborted,
  downloadImageUrl,
  parseSizeDimensions
} from "./utils";

function extractDashScopeOrigin(endpoint: string): string {
  const trimmed = endpoint.trim().replace(/\/+$/, "");
  try {
    return new URL(trimmed).origin;
  } catch {
    return trimmed
      .replace(/\/api\/v1\/services\/aigc\/text2image\/image-synthesis$/i, "")
      .replace(/\/compatible-mode\/v1$/i, "")
      .replace(/\/api\/v1$/i, "");
  }
}

function buildDashScopeSubmitUrl(endpoint: string, origin: string): string {
  const trimmed = endpoint.trim().replace(/\/+$/, "");
  if (trimmed.endsWith("/image-synthesis")) return trimmed;
  return `${origin}/api/v1/services/aigc/text2image/image-synthesis`;
}

export class DashScopeImageProvider implements ImageProvider {
  private readonly pollIntervalMs: number;
  private readonly maxPollAttempts: number;

  constructor(
    private readonly config: ImageEndpointConfig,
    private readonly privacyMode: string = "local_only",
    options?: { pollIntervalMs?: number; maxPollAttempts?: number }
  ) {
    this.pollIntervalMs = options?.pollIntervalMs ?? 1500;
    this.maxPollAttempts = options?.maxPollAttempts ?? 100;
  }

  async generate(
    request: ImageGenerationRequest,
    signal?: AbortSignal
  ): Promise<GeneratedImage[]> {
    assertNotAborted(signal);

    const privacy = validateEndpointPrivacy(this.config.endpoint, this.privacyMode);
    if (!privacy.allowed) {
      throw new Error(privacy.reason || "Privacy policy blocked DashScope endpoint");
    }

    const origin = extractDashScopeOrigin(this.config.endpoint);
    const submitUrl = buildDashScopeSubmitUrl(this.config.endpoint, origin);
    const dims = parseSizeDimensions(request.size);
    const count = Math.min(4, Math.max(1, request.count ?? 1));

    const headers: Record<string, string> = {
      "Content-Type": "application/json",
      "X-DashScope-Async": "enable"
    };
    if (this.config.apiKey.trim()) {
      headers["Authorization"] = `Bearer ${this.config.apiKey.trim()}`;
    }

    if (request.referenceImages?.length) {
      if (!/^qwen-image-(?:edit|2\.0)/i.test(this.config.modelId)) {
        throw new Error("当前通义文生图模型不支持参考图，请切换到 Qwen-Image-Edit 或 Qwen-Image-2.0。");
      }
      const limit = this.config.modelId === "qwen-image-edit" ? 1 : 3;
      if (request.referenceImages.length > limit) throw new Error("当前通义模型最多支持 " + limit + " 张参考图。");
      delete headers["X-DashScope-Async"];
      const content = [
        ...request.referenceImages.map(ref => ({
          image: "data:" + ref.mime + ";base64," + Buffer.from(ref.bytes).toString("base64")
        })),
        { text: request.prompt }
      ];
      const response = await fetch(origin + "/api/v1/services/aigc/multimodal-generation/generation", {
        method: "POST", headers, signal,
        body: JSON.stringify({
          model: this.config.modelId.trim(),
          input: { messages: [{ role: "user", content }] },
          parameters: { n: count, prompt_extend: false, size: dims.width + "*" + dims.height }
        })
      });
      if (!response.ok) throw new Error("通义图片编辑请求失败 HTTP " + response.status);
      const data = await response.json() as {
        output?: { choices?: { message?: { content?: { image?: string }[] } }[] }
      };
      const urls = data.output?.choices?.flatMap(choice => choice.message?.content ?? []) ?? [];
      return this.collectResults(urls.map(item => ({ url: item.image })), signal);
    }

    const submitResp = await fetch(submitUrl, {
      method: "POST",
      headers,
      body: JSON.stringify({
        model: this.config.modelId.trim(),
        input: { prompt: request.prompt },
        parameters: {
          size: `${dims.width}*${dims.height}`,
          n: count
        }
      }),
      signal
    });

    if (!submitResp.ok) {
      const errorText = await submitResp.text().catch(() => "");
      throw new Error(
        `DashScope Image API HTTP ${submitResp.status}: ${errorText.slice(0, 400) || submitResp.statusText}`
      );
    }

    const submitJson = (await submitResp.json()) as {
      code?: string;
      message?: string;
      output?: {
        task_id?: string;
        task_status?: string;
        results?: Array<{ url?: string }>;
        code?: string;
        message?: string;
      };
    };

    const immediateResults = submitJson.output?.results;
    const taskId = submitJson.output?.task_id;
    if (!taskId && Array.isArray(immediateResults) && immediateResults.length > 0) {
      return this.collectResults(immediateResults, signal);
    }
    if (!taskId) {
      const errDetail = submitJson.message || submitJson.output?.message || "missing task_id";
      throw new Error(`DashScope Image API failed to create task (${errDetail}).`);
    }

    const taskUrl = `${origin}/api/v1/tasks/${encodeURIComponent(taskId)}`;
    const pollHeaders: Record<string, string> = {};
    if (this.config.apiKey.trim()) {
      pollHeaders["Authorization"] = `Bearer ${this.config.apiKey.trim()}`;
    }

    for (let attempt = 0; attempt < this.maxPollAttempts; attempt++) {
      await abortableSleep(this.pollIntervalMs, signal);

      const pollResp = await fetch(taskUrl, {
        method: "GET",
        headers: pollHeaders,
        signal
      });
      if (!pollResp.ok) {
        const errorText = await pollResp.text().catch(() => "");
        throw new Error(
          `DashScope task poll HTTP ${pollResp.status}: ${errorText.slice(0, 400) || pollResp.statusText}`
        );
      }

      const pollJson = (await pollResp.json()) as {
        code?: string;
        message?: string;
        output?: {
          task_status?: string;
          results?: Array<{ url?: string }>;
          code?: string;
          message?: string;
        };
      };

      const status = (pollJson.output?.task_status ?? "").toUpperCase();
      if (status === "SUCCEEDED") {
        const items = pollJson.output?.results ?? [];
        if (items.length === 0) {
          throw new Error("DashScope task succeeded without output image results.");
        }
        return this.collectResults(items, signal);
      }
      if (status === "FAILED" || status === "CANCELED" || status === "UNKNOWN") {
        const code = pollJson.output?.code || pollJson.code || status;
        const msg = pollJson.output?.message || pollJson.message || "Task failed";
        throw new Error(`DashScope image task ${status} (${code}): ${msg}`);
      }
    }

    throw new Error("DashScope image generation timed out while polling task status.");
  }

  private async collectResults(
    items: Array<{ url?: string }>,
    signal?: AbortSignal
  ): Promise<GeneratedImage[]> {
    const out: GeneratedImage[] = [];
    for (const item of items) {
      assertNotAborted(signal);
      if (typeof item.url === "string" && item.url.trim()) {
        out.push(
          await downloadImageUrl(item.url.trim(), {
            privacyMode: this.privacyMode,
            signal
          })
        );
      }
    }
    if (out.length === 0) {
      throw new Error("DashScope image results contained no valid image URLs.");
    }
    return out;
  }
}
