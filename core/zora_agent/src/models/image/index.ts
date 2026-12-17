import { DashScopeImageProvider } from "./dashscopeImage";
import { GeminiImageProvider } from "./geminiImage";
import { MiniMaxImageProvider } from "./minimaxImage";
import { MockImageProvider } from "./mockImage";
import { OpenAIImageProvider } from "./openaiImage";
import type { ImageEndpointConfig, ImageProvider } from "./types";

export type {
  GeneratedImage,
  ImageEndpointConfig,
  ImageGenerationRequest,
  ImageProvider
} from "./types";
export { DashScopeImageProvider } from "./dashscopeImage";
export { GeminiImageProvider } from "./geminiImage";
export { MiniMaxImageProvider } from "./minimaxImage";
export { MockImageProvider } from "./mockImage";
export { OpenAIImageProvider } from "./openaiImage";

export function createImageProvider(
  config: ImageEndpointConfig,
  privacyMode: string = "local_only"
): ImageProvider {
  const provider = config.provider.trim().toLowerCase();
  const endpoint = config.endpoint.trim().toLowerCase();
  const modelId = config.modelId.trim();

  if (provider === "mock" || endpoint === "local" || modelId === "mock-image") {
    return new MockImageProvider();
  }
  if (
    provider === "qwen" ||
    endpoint.includes("dashscope") ||
    endpoint.includes("maas.aliyuncs.com")
  ) {
    return new DashScopeImageProvider(config, privacyMode);
  }
  if (
    provider === "minimax" ||
    endpoint.includes("minimaxi.com") ||
    endpoint.includes("minimax.chat")
  ) {
    return new MiniMaxImageProvider(config, privacyMode);
  }
  if (
    provider === "gemini" ||
    endpoint.includes("generativelanguage.googleapis.com")
  ) {
    return new GeminiImageProvider(config, privacyMode);
  }
  return new OpenAIImageProvider(config, privacyMode);
}
