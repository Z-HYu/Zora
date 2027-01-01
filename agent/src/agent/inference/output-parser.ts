import { t } from '../../i18n/locale';
import type { ModelStreamEvent, ModelToolCall } from '../../models/types';
import type { AgentModelResult, ToolCallRequest } from '../run/state';
import { parsePromptToolCalls, TOOL_OPEN, visibleTextEnd } from '../tool-calling/prompt/output';
import type { CollectOptions } from './types';

export type { CollectOptions } from './types';

/**
 * 汇总模型输出。优先处理结构化调用，原生协议的正文始终按普通文本展示。
 * 模型流报错或增量回调失败时中止解析并向调用方抛出错误。
 */
export async function collectModelResult(
  stream: AsyncIterable<ModelStreamEvent>,
  options: CollectOptions,
): Promise<AgentModelResult> {
  const messageId = options.messageId ?? crypto.randomUUID();
  let text = options.replyPrefix ?? '';
  let sent = text.length;
  const echo = options.echoPrefix ?? '';
  let matched = 0;
  let inToolBlock = false;
  const structured: ModelToolCall[] = [];

  for await (const chunk of stream) {
    if (chunk.error) {
      throw new Error(chunk.error);
    }
    if (chunk.toolCall && chunk.toolCalls?.length) throw new Error(t('model.invalidToolCall'));
    if (chunk.toolCall) structured.push(chunk.toolCall);
    if (chunk.toolCalls) for (const call of chunk.toolCalls) structured.push(call);
    if (chunk.reasoning) {
      await options.onReasoningDelta?.(chunk.reasoning);
    }
    if (chunk.text) {
      let delta = chunk.text;
      // 只有续写前缀完整重现时才去重，部分匹配可能是新句子的开头。
      if (matched < echo.length) {
        if (echo.startsWith(delta, matched)) {
          matched += delta.length;
          continue;
        }
        const rest = echo.slice(matched);
        delta = delta.startsWith(rest) ? delta.slice(rest.length) : echo.slice(0, matched) + delta;
        matched = echo.length;
      }
      text += delta;
      if (!inToolBlock) {
        const end = options.protocol === 'native' ? text.length : visibleTextEnd(text, sent);
        if (end > sent) await options.onDelta?.(messageId, text.slice(sent, end));
        sent = end;
        inToolBlock = text.length - sent >= TOOL_OPEN.length;
      }
    }
  }

  if (matched > 0 && matched < echo.length) {
    const suffix = echo.slice(0, matched);
    text += suffix;
    await options.onDelta?.(messageId, suffix);
    sent = text.length;
  }
  const calls = structured.length || !inToolBlock ? structured : parsePromptToolCalls(text.slice(sent));
  if (calls.length) {
    // 本地后端可直接返回已识别的命令，由执行层校验权限并记录策略拒绝事件。
    if (!structured.length && options.protocol === 'none') throw new Error(t('agent.denied'));
    const ids = calls.flatMap((call) => call.id ? [call.id] : []);
    if (ids.length !== new Set(ids).size) throw new Error(t('model.invalidToolCall'));
    const toolCalls = calls.map((call): ToolCallRequest => ({
      id: crypto.randomUUID(),
      runId: options.runId,
      toolName: call.name,
      input: call.arguments ?? {},
      ...(options.protocol === 'native' && {
        nativeCall: { ...call, sourceModelId: options.sourceModelId, sourceModelKey: options.sourceModelKey },
      }),
      skillId: options.skillId,
      createdAt: Date.now(),
    }));
    return { type: 'tool_call', text: text.slice(0, sent), toolCalls };
  }

  if (sent < text.length) await options.onDelta?.(messageId, text.slice(sent));
  return { type: 'final', messageId, text };
}
