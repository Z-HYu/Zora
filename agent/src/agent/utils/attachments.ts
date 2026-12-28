import { existsSync, readFileSync, statSync } from 'node:fs';
import path from 'node:path';
import type { ContentPart } from '../../events/protocol';
import { t } from '../../i18n/locale';
import type { ImageResolution } from '../context/types';
import type { MessageAttachment } from '../run/state';

const MAX_IMAGE_ATTACHMENT_BYTES = 10 * 1024 * 1024;
const IMAGE_MIME_BY_EXT: Record<string, string> = {
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.webp': 'image/webp',
  '.gif': 'image/gif',
};

/** 按文件扩展名推断图片 MIME 类型，无法识别时由调用方决定是否按图片处理。 */
function inferImageMimeFromName(fileName?: string): string | undefined {
  if (!fileName) return undefined;
  return IMAGE_MIME_BY_EXT[path.extname(fileName).toLowerCase()];
}

/** 从协议消息提取附件引用，按声明类型和文件名识别图片，不读取文件内容。 */
export function extractAttachments(parts: ContentPart[]): MessageAttachment[] {
  const result: MessageAttachment[] = [];
  for (const part of parts) {
    if (part.type !== 'image' && part.type !== 'file') continue;
    const rawPath = 'path' in part && typeof part.path === 'string' && part.path.trim() ? part.path : undefined;
    const rawUri = 'uri' in part && typeof part.uri === 'string' && part.uri.trim() ? part.uri : undefined;
    const ref = rawPath ?? rawUri;
    const rawName = 'name' in part && typeof part.name === 'string' && part.name.trim() ? part.name.trim() : undefined;
    const name = rawName ?? (ref ? path.basename(ref) : part.type === 'image' ? t('agent.attachmentImage') : t('agent.attachmentFile'));
    const rawMime = 'mime' in part && typeof part.mime === 'string' && part.mime.trim() ? part.mime.trim() : undefined;
    const inferredMime = inferImageMimeFromName((rawPath ?? rawName ?? rawUri)?.split('?', 1)[0]);
    const isImage =
      part.type === 'image' ||
      Boolean(rawMime?.startsWith('image/')) ||
      Boolean(inferredMime);
    const mime = rawMime ?? inferredMime ?? (isImage ? 'image/png' : 'application/octet-stream');
    const size = 'size' in part && typeof part.size === 'number' ? part.size : undefined;
    result.push({
      kind: isImage ? 'image' : 'file',
      name,
      ...(rawPath ? { path: rawPath } : {}),
      ...(rawUri ? { uri: rawUri } : {}),
      mime,
      ...(size !== undefined ? { size } : {}),
    });
  }
  return result;
}

/** 只读取大小在限制内的普通文件，优先采用附件声明的 MIME 类型。 */
function readLocalImage(localPath: string, mime?: string): ImageResolution {
  try {
    if (!existsSync(localPath)) return { reason: `file not found: ${localPath}` };
    const stat = statSync(localPath);
    if (!stat.isFile()) return { reason: 'not a file' };
    if (stat.size > MAX_IMAGE_ATTACHMENT_BYTES) return { reason: 'exceeds 10MB limit' };

    const imageMime = mime || inferImageMimeFromName(localPath) || 'image/png';
    const base64 = readFileSync(localPath, 'base64');
    return { url: `data:${imageMime};base64,${base64}` };
  } catch {
    return { reason: 'unreadable' };
  }
}

/** 远程地址和图片数据 URI 直接透传，其余附件按本地路径解析。 */
export function resolveImageAttachment(att: MessageAttachment): ImageResolution {
  const uri = att.uri?.trim();
  if (uri && /^(?:https?:\/\/|data:image\/)/i.test(uri)) return { url: uri };

  let localPath = (att.path ?? att.uri)?.trim();
  if (!localPath || /^(?:https?:|data:)/i.test(localPath)) {
    return { reason: 'missing path' };
  }
  if (localPath.startsWith('file://')) {
    try {
      localPath = decodeURIComponent(new URL(localPath).pathname);
    } catch {
      localPath = localPath.slice('file://'.length);
    }
    if (!localPath) return { reason: 'missing path' };
  }
  return readLocalImage(localPath, att.mime);
}
