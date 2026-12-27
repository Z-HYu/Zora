import { t } from "../../i18n/locale";
import type {
  GeneratedImage,
  ImageGenerationRequest,
  ImageProvider
} from "./types";

/**
 * Valid 8x8 RGBA solid-color PNG (generated offline without native image libs)
 * used for local mock mode & deterministic end-to-end testing.
 */
const MOCK_PNG_BASE64 =
  "iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAYAAADED76LAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==";

function parseRequestedSize(size?: string): { width: number; height: number } {
  const m = size?.match(/^(\d+)x(\d+)$/i);
  if (!m) return { width: 8, height: 8 };
  return {
    width: Math.max(1, Number(m[1]) || 8),
    height: Math.max(1, Number(m[2]) || 8)
  };
}

export class MockImageProvider implements ImageProvider {
  async generate(
    request: ImageGenerationRequest,
    signal?: AbortSignal
  ): Promise<GeneratedImage[]> {
    if (signal?.aborted) {
      throw Object.assign(new Error(t("image.aborted")), { aborted: true });
    }
    if (request.referenceImages?.length) throw new Error(t("image.mock"));
    const count = Math.min(4, Math.max(1, request.count ?? 1));
    const bytes = Uint8Array.from(Buffer.from(MOCK_PNG_BASE64, "base64"));
    const { width, height } = parseRequestedSize(request.size);
    const out: GeneratedImage[] = [];
    for (let i = 0; i < count; i++) {
      out.push({
        data: bytes,
        mime: "image/png",
        width,
        height,
        revisedPrompt: `[mock-image] ${request.prompt}`
      });
    }
    return out;
  }
}
