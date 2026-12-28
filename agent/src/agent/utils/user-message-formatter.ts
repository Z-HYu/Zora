import { t } from '../../i18n/locale';
import type { ContentPart } from '../../models/types';
import type { AgentMessage } from '../run/state';
import { resolveImageAttachment } from './attachments';

const MAX_IMAGES_PER_MESSAGE = 4;

/**
 * 将用户消息组装为模型输入，保留原消息和附件不变。
 * 仅在 includeImageBytes 为真时解析图片，每条消息最多附加四张。
 * 普通文件、超限或无法读取的图片只保留文字说明。没有可用图片时返回纯文本。
 */
export function formatUserModelContent(
  msg: AgentMessage,
  includeImageBytes: boolean,
): string | ContentPart[] {
  if (!msg.attachments?.length) return msg.content;

  const notes: string[] = [];
  const imageParts: ContentPart[] = [];
  for (const att of msg.attachments) {
    if (att.kind === 'file' || !includeImageBytes || imageParts.length >= MAX_IMAGES_PER_MESSAGE) {
      const location = att.path ? ` (${att.path})` : '';
      notes.push(`[Attached ${att.kind}: ${att.name}${location}]`);
      continue;
    }

    const image = resolveImageAttachment(att);
    if ('reason' in image) {
      notes.push(`[Attached image: ${att.name} (${image.reason})]`);
    } else {
      imageParts.push({ type: 'image_url', image_url: image });
    }
  }

  const text = [msg.content.trim(), ...notes].filter(Boolean).join('\n\n');
  if (!imageParts.length) return text || msg.content;
  return [{ type: 'text', text: text || t('agent.uploadedImage') }, ...imageParts];
}
