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

/** 工具调度方式。仅显式声明可并行的低风险工具可同时执行。 */
export type ToolExecutionMode = 'serial' | 'parallel';

/** 运行时工具定义，提供模型可见的声明、调度约束和实际执行入口。 */
export interface Tool {
  /** 省略时按串行工具处理，审批工具始终串行。 */
  readonly executionMode?: ToolExecutionMode;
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
