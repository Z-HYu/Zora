import { t } from '../i18n/locale';
import { open } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { detectImageMime } from '../artifacts';
import type { ImageReference } from '../models/image/types';
import { throwIfAborted, type ToolExecutionContext } from './types';

const MAX_BYTES = 10 * 1024 * 1024;

// Only accept files supplied with the current turn, never paths from tool arguments.
export async function readReferences(context?: ToolExecutionContext, signal?: AbortSignal) {
  const attachments = context?.imageAttachments ?? [];
  if (attachments.some((a) => a.kind !== 'image')) {
    throw new Error(t('image.attachments'));
  }
  if (attachments.length > 4) throw new Error(t('image.limit'));
  const refs: ImageReference[] = [];
  for (const attachment of attachments) {
    throwIfAborted(signal);
    const source = attachment.path || attachment.uri || '';
    const index = refs.length + 1;
    let bytes: Buffer;
    if (/^data:image\/[\w+.-]+;base64,/i.test(source)) {
      const base64 = source.slice(source.indexOf(',') + 1);
      if (base64.length > Math.ceil(MAX_BYTES / 3) * 4) throw new Error(t('image.tooLarge', index));
      bytes = Buffer.from(base64, 'base64');
    } else {
      if (!context?.allowLocalImages || !source || /^https?:/i.test(source)) {
        throw new Error(t('image.upload', index));
      }
      const file = await open(source.startsWith('file:') ? fileURLToPath(source) : source, 'r')
        .catch(() => { throw new Error(t('image.read', index)); });
      try {
        const stat = await file.stat();
        if (!stat.isFile() || stat.size > MAX_BYTES) throw new Error(t('image.file', index));
        bytes = await file.readFile({ signal });
      } finally {
        await file.close();
      }
    }
    const mime = detectImageMime(bytes);
    if (bytes.length > MAX_BYTES || !['image/png', 'image/jpeg', 'image/webp'].includes(mime)) {
      throw new Error(t('image.format', index));
    }
    refs.push({ mime, bytes });
  }
  return refs;
}
