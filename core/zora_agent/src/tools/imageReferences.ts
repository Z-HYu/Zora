import { open } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { detectImageMime } from "../agent/artifacts";
import type { ImageReference } from "../models/image/types";
import { throwIfAborted, type ToolExecutionContext } from "./types";

const MAX_BYTES = 10 * 1024 * 1024;

// Only accept files supplied with the current turn, never paths from tool arguments.
export async function readReferences(context?: ToolExecutionContext, signal?: AbortSignal) {
  const attachments = context?.imageAttachments ?? [];
  if (attachments.some(a => a.kind !== "image")) {
    throw new Error("生图直连仅支持图片附件，请移除其他文件。");
  }
  if (attachments.length > 4) throw new Error("每次最多使用 4 张参考图，请减少图片数量。");
  const refs: ImageReference[] = [];
  for (const attachment of attachments) {
    throwIfAborted(signal);
    const source = attachment.path || attachment.uri || "";
    const label = "参考图 " + (refs.length + 1);
    let bytes: Buffer;
    if (/^data:image\/[\w+.-]+;base64,/i.test(source)) {
      const base64 = source.slice(source.indexOf(",") + 1);
      if (base64.length > Math.ceil(MAX_BYTES / 3) * 4) throw new Error(label + " 超过 10 MB。");
      bytes = Buffer.from(base64, "base64");
    } else {
      if (!context?.allowLocalImages || !source || /^https?:/i.test(source)) {
        throw new Error(label + " 不可用，请从本机重新上传图片。");
      }
      const file = await open(source.startsWith("file:") ? fileURLToPath(source) : source, "r")
        .catch(() => { throw new Error(label + " 无法读取，请重新上传。"); });
      try {
        const stat = await file.stat();
        if (!stat.isFile() || stat.size > MAX_BYTES) throw new Error(label + " 必须是 10 MB 以内的文件。");
        bytes = await file.readFile({ signal });
      } finally {
        await file.close();
      }
    }
    const mime = detectImageMime(bytes);
    if (bytes.length > MAX_BYTES || !["image/png", "image/jpeg", "image/webp"].includes(mime)) {
      throw new Error(label + " 无效，请使用 10 MB 以内的 PNG、JPEG 或 WebP 图片。");
    }
    refs.push({ mime, bytes });
  }
  return refs;
}
