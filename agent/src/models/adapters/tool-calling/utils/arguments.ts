import { t } from '../../../../i18n/locale';

/** 只接受 JSON 对象，避免将数组或标量误当成工具定义或参数。 */
export function asRecord(value: unknown): Record<string, unknown> | undefined {
  if (value && typeof value === 'object' && !Array.isArray(value)) return value as Record<string, unknown>;
  return undefined;
}

/** 在收齐分片后解码一次参数，报错时不回显模型生成的参数原文。 */
export function parseArguments(value: unknown): Record<string, unknown> {
  if (typeof value === 'string') {
    try {
      value = JSON.parse(value);
    } catch {
      throw new Error(t('model.invalidToolCall'));
    }
  }
  const args = asRecord(value);
  if (!args) throw new Error(t('model.invalidToolCall'));
  return args;
}
