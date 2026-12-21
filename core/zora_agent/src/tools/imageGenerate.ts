import { readReferences } from "./imageReferences";
import { saveBinaryArtifact } from "../agent/artifacts";
import { createImageProvider } from "../models/image";
import { modelRouter, validateEndpointPrivacy } from "../models/router";
import { imageToolSchema, resolveImageParameters } from "../models/parameterResolver";
import { throwIfAborted, type Tool, type ToolExecutionContext } from "./types";

export class ImageGenerateTool implements Tool {
  name = "image.generate";
  description = "Generate image(s) from a text prompt using the configured image generation model.";
  risk: "low" = "low";
  timeoutMs = 180_000;
  get inputSchema() {
    return imageToolSchema(modelRouter.getActiveImageEndpoint());
  }

  async execute(
    input: Record<string, unknown>,
    signal?: AbortSignal,
    context?: ToolExecutionContext
  ) {
    throwIfAborted(signal);
    const prompt = typeof input?.["prompt"] === "string" ? input["prompt"] : "";
    if (!prompt.trim()) {
      throw new Error("image.generate requires a non-empty prompt.");
    }

    const endpoint = modelRouter.getActiveImageEndpoint();
    if (!endpoint) {
      throw new Error(
        "未配置图片生成模型，请在「设置 -> 模型 -> 图片生成」中先添加并启用图片模型。"
      );
    }

    const privacyMode = context?.privacyMode ?? "local_only";
    const privacy = validateEndpointPrivacy(endpoint.endpoint, privacyMode);
    if (!privacy.allowed) {
      throw new Error(
        privacy.reason ||
          `隐私模式 (${privacyMode}) 禁止访问图片生成端点 (${endpoint.endpoint})。`
      );
    }

    const { prompt: _, ...parameters } = input;
    const plan = resolveImageParameters(endpoint, parameters, context?.exactImageSize);
    const provider = createImageProvider(endpoint, privacyMode);
    const referenceImages = await readReferences(context, signal);
    const generated = await provider.generate({
      prompt, ...plan.resolved, ...(referenceImages.length && { referenceImages })
    }, signal);
    throwIfAborted(signal);

    if (!generated.length) {
      throw new Error("Image provider returned no images.");
    }

    const runId = context?.runId ?? "run_adhoc";
    const toolCallId = context?.toolCallId ?? `tc_${Date.now().toString(36)}`;
    const saved = generated.map((img, index) => {
      const suffix = generated.length > 1 ? `_${index + 1}` : "";
      const artifactId = `img_${toolCallId.replace(/[^a-zA-Z0-9_-]/g, "_")}${suffix}`;
      const stored = saveBinaryArtifact({
        runId,
        toolCallId,
        toolName: this.name,
        artifactId,
        bytes: img.data,
        mime: img.mime,
        width: img.width,
        height: img.height,
        modelId: endpoint.modelId,
        provider: endpoint.provider,
        prompt,
        revisedPrompt: img.revisedPrompt
      });
      return {
        artifactId: stored.artifactId,
        uri: stored.uri,
        path: stored.absPath,
        mime: stored.mime,
        width: stored.width,
        height: stored.height,
        bytes: stored.bytes,
        revisedPrompt: img.revisedPrompt
      };
    });

    const primary = saved[0]!;
    return {
      ok: true,
      parameters: plan.trace({ width: primary.width, height: primary.height, count: saved.length }),
      artifactId: primary.artifactId,
      uri: primary.uri,
      path: primary.path,
      mime: primary.mime,
      width: primary.width,
      height: primary.height,
      bytes: primary.bytes,
      model: endpoint.modelId,
      provider: endpoint.provider,
      referenceCount: referenceImages.length,
      prompt,
      ...(primary.revisedPrompt ? { revisedPrompt: primary.revisedPrompt } : {}),
      images: saved
    };
  }
}
