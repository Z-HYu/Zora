import { t } from '../i18n/locale';
import type { PrivacyMode } from '../events/protocol';

export interface ToolExecutionContext {
  exactImageSize?: string;
  imageAttachments?: readonly import('../agent/run/state').MessageAttachment[];
  allowLocalImages?: boolean;
  runId: string;
  toolCallId: string;
  privacyMode: PrivacyMode;
  signal?: AbortSignal;
}

export interface Tool {
  /** 注册、模型声明及执行阶段共用的名称，使用小写字母、数字和下划线。 */
  name: string;
  description: string;
  inputSchema: any; // JSON Schema declaration of tool parameters
  risk: 'low' | 'medium' | 'high';
  /** Optional per-tool timeout override (ms), e.g. 180s for image generation. */
  timeoutMs?: number;
  execute(
    input: any,
    signal?: AbortSignal,
    context?: ToolExecutionContext
  ): Promise<any>;
}

export function abortedError(): Error {
  return Object.assign(new Error(t('tool.aborted')), { aborted: true });
}

export function throwIfAborted(signal?: AbortSignal): void {
  if (signal?.aborted) throw abortedError();
}
