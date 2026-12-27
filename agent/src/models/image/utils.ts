import { fetchModel } from "../transport";
import { t } from "../../i18n/locale";
import { detectImageMime, probeImageDimensions } from "../../artifacts";
import { validateEndpointPrivacy } from "../networkPrivacy";
import type { GeneratedImage } from "./types";

export const MAX_IMAGE_BYTES = 25 * 1024 * 1024;

export function assertNotAborted(signal?: AbortSignal): void {
  if (signal?.aborted) {
    throw Object.assign(new Error(t("image.aborted")), { aborted: true });
  }
}

export function parseSizeDimensions(size?: string): { width: number; height: number } {
  const m = size?.trim().match(/^(\d+)\s*[x*]\s*(\d+)$/i);
  if (!m) return { width: 1024, height: 1024 };
  return {
    width: Math.max(64, Number(m[1]) || 1024),
    height: Math.max(64, Number(m[2]) || 1024)
  };
}

const STANDARD_ASPECT_RATIOS: ReadonlyArray<readonly [string, number]> = [
  ["1:1", 1],
  ["16:9", 16 / 9],
  ["9:16", 9 / 16],
  ["4:3", 4 / 3],
  ["3:4", 3 / 4],
  ["3:2", 3 / 2],
  ["2:3", 2 / 3]
];

export function sizeToAspectRatio(size?: string): string {
  const { width, height } = parseSizeDimensions(size);
  const ratio = width / Math.max(1, height);
  let bestLabel = "1:1";
  let bestDiff = Number.POSITIVE_INFINITY;
  for (const [label, target] of STANDARD_ASPECT_RATIOS) {
    const diff = Math.abs(ratio - target);
    if (diff < bestDiff) {
      bestDiff = diff;
      bestLabel = label;
    }
  }
  return bestLabel;
}

export function decodeBase64Image(
  b64: string,
  opts?: { fallbackMime?: string; revisedPrompt?: string }
): GeneratedImage {
  const cleaned = b64.replace(/^data:[^;]+;base64,/i, "").trim();
  const bytes = Uint8Array.from(Buffer.from(cleaned, "base64"));
  if (bytes.byteLength === 0) {
    throw new Error(t("image.emptyBase64"));
  }
  if (bytes.byteLength > MAX_IMAGE_BYTES) {
    throw new Error(t("image.generatedLimit", MAX_IMAGE_BYTES));
  }
  const mime = detectImageMime(bytes, opts?.fallbackMime || "image/png");
  const dims = probeImageDimensions(bytes, mime);
  return {
    data: bytes,
    mime,
    width: dims.width,
    height: dims.height,
    revisedPrompt: opts?.revisedPrompt
  };
}

export async function downloadImageUrl(
  url: string,
  opts: { privacyMode: string; signal?: AbortSignal; revisedPrompt?: string }
): Promise<GeneratedImage> {
  assertNotAborted(opts.signal);
  const dlPrivacy = validateEndpointPrivacy(url, opts.privacyMode);
  if (!dlPrivacy.allowed) {
    throw new Error(dlPrivacy.reason || t("image.downloadBlocked"));
  }

  const imgResp = await fetchModel(url, { signal: opts.signal });
  if (!imgResp.ok) {
    throw new Error(t("image.downloadFailed", imgResp.status));
  }
  const lenHeader = Number(imgResp.headers.get("content-length") ?? 0);
  if (Number.isFinite(lenHeader) && lenHeader > MAX_IMAGE_BYTES) {
    throw new Error(t("image.downloadLimit", MAX_IMAGE_BYTES));
  }
  const buf = new Uint8Array(await imgResp.arrayBuffer());
  if (buf.byteLength === 0 || buf.byteLength > MAX_IMAGE_BYTES) {
    throw new Error(t("image.downloadRange"));
  }
  const contentType = imgResp.headers.get("content-type")?.split(";")[0]?.trim();
  const mime = detectImageMime(buf, contentType || "");
  if (!mime.startsWith("image/")) {
    throw new Error(t("image.unsupported", mime || t("image.unknownFormat")));
  }
  const dims = probeImageDimensions(buf, mime);
  return {
    data: buf,
    mime,
    width: dims.width,
    height: dims.height,
    revisedPrompt: opts.revisedPrompt
  };
}

export function abortableSleep(ms: number, signal?: AbortSignal): Promise<void> {
  assertNotAborted(signal);
  return new Promise<void>((resolve, reject) => {
    // Abort listeners run in the caller's context, which may belong to another client.
    const abortMessage = t("image.aborted");
    const onAbort = () => {
      clearTimeout(timer);
      reject(Object.assign(new Error(abortMessage), { aborted: true }));
    };
    const timer = setTimeout(() => {
      signal?.removeEventListener("abort", onAbort);
      resolve();
    }, ms);
    signal?.addEventListener("abort", onAbort, { once: true });
  });
}
