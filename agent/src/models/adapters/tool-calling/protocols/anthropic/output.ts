import type { ModelToolCall, ModelToolDefinition } from '../../../../types';
import type { ToolCallParser } from '../../types';
import { asRecord } from '../../utils/arguments';
import { finishCalls, invalidCall, readCall } from '../../utils/validation';

/** 按 Anthropic 内容块索引合并输入，只回传已签名或已隐藏的思考块。 */
export function createParser(tools: readonly ModelToolDefinition[]): ToolCallParser {
  const byIndex = new Map<number, ModelToolCall>();
  const pendingArgs = new Map<number, string>();
  let complete = false;
  const thinkingBlocks: Record<string, unknown>[] = [];
  let thinking: { index: number; text: string; signature: string } | undefined;

  function start(index: unknown, block: Record<string, unknown>): void {
    if (typeof index !== 'number' || !Number.isSafeInteger(index) || index < 0 || complete || byIndex.has(index)) {
      invalidCall();
    }
    if (block['type'] === 'tool_use') {
      byIndex.set(index, readCall(block['id'], block['name'], block['input']));
      pendingArgs.set(index, '');
    } else if (block['type'] === 'thinking' && tools.length) {
      thinking = {
        index,
        text: typeof block['thinking'] === 'string' ? block['thinking'] : '',
        signature: typeof block['signature'] === 'string' ? block['signature'] : '',
      };
    } else if (block['type'] === 'redacted_thinking' && tools.length) {
      const data = block['data'];
      if (typeof data === 'string' && data) thinkingBlocks.push({ type: 'redacted_thinking', data });
    }
  }

  function append(index: unknown, delta: Record<string, unknown>): void {
    if (delta['type'] === 'input_json_delta') {
      const fragment = delta['partial_json'];
      if (typeof index !== 'number' || typeof fragment !== 'string') invalidCall();
      const previous = pendingArgs.get(index);
      if (previous === undefined) invalidCall();
      pendingArgs.set(index, previous + fragment);
    } else if (thinking && index === thinking.index) {
      if (delta['type'] === 'thinking_delta' && typeof delta['thinking'] === 'string') {
        thinking.text += delta['thinking'];
      } else if (delta['type'] === 'signature_delta' && typeof delta['signature'] === 'string') {
        thinking.signature += delta['signature'];
      }
    }
  }

  return {
    accept(data) {
      const index = data['index'];
      const delta = asRecord(data['delta']);
      switch (data['type']) {
        case 'content_block_start':
          start(index, asRecord(data['content_block']) ?? invalidCall());
          break;
        case 'content_block_delta':
          append(index, delta ?? invalidCall());
          break;
        case 'content_block_stop':
          if (thinking && index === thinking.index) {
            if (thinking.signature) {
              thinkingBlocks.push({ type: 'thinking', thinking: thinking.text, signature: thinking.signature });
            }
            thinking = undefined;
          }
          if (typeof index === 'number' && byIndex.has(index)) {
            const json = pendingArgs.get(index);
            if (json === undefined) invalidCall();
            if (json) byIndex.get(index)!.arguments = json;
            pendingArgs.delete(index);
          }
          break;
        case 'message_delta':
          if (!delta?.['stop_reason']) return;
          if ((delta['stop_reason'] === 'tool_use') !== (byIndex.size > 0)) invalidCall();
          if (pendingArgs.size) invalidCall();
          complete = true;
          break;
        case 'message_stop':
          if (pendingArgs.size) invalidCall();
          complete = true;
          break;
      }
    },
    finish() {
      // 非工具块也占用块索引。按索引排序后，只给首个调用附上消息级思考块。
      const calls = [...byIndex].sort(([a], [b]) => a - b).map(([, call]) => call);
      if (calls[0] && thinkingBlocks.length) calls[0].thinkingBlocks = thinkingBlocks;
      return finishCalls(tools, calls, complete);
    },
  };
}
