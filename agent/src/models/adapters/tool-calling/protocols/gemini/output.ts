import type { ModelToolCall, ModelToolDefinition } from '../../../../types';
import type { ToolCallParser } from '../../types';
import { asRecord } from '../../utils/arguments';
import { finishCalls, invalidCall, readCall } from '../../utils/validation';

/** 解析 Gemini 首个候选中的完整函数调用，签名须与调用位于同一片段。 */
export function createParser(tools: readonly ModelToolDefinition[]): ToolCallParser {
  const calls: ModelToolCall[] = [];
  let complete = false;
  return {
    accept(data) {
      const candidates = data['candidates'];
      const first = Array.isArray(candidates) ? asRecord(candidates[0]) : undefined;
      if (!first || (first['index'] ?? 0) !== 0) return;
      const parts = asRecord(first['content'])?.['parts'];
      if (Array.isArray(parts)) {
        for (const value of parts) {
          const part = asRecord(value);
          if (!part || part['thought'] === true || part['functionCall'] == null) continue;
          if (complete) invalidCall();
          const fn = asRecord(part['functionCall']);
          // 本端点未请求按 JSON 路径发送参数片段，禁止将残缺参数当作空对象执行。
          if (!fn || fn['partialArgs'] != null || fn['willContinue']) invalidCall();
          const call = readCall(fn['id'], fn['name'], fn['args']);
          const signature = part['thoughtSignature'];
          if (typeof signature === 'string' && signature) call.thoughtSignature = signature;
          calls.push(call);
        }
      }
      const reason = first['finishReason'];
      if (reason === 'MALFORMED_FUNCTION_CALL' || reason === 'UNEXPECTED_TOOL_CALL') invalidCall();
      if (reason) {
        if (calls.length && reason !== 'STOP') invalidCall();
        complete = true;
      }
    },
    finish: () => finishCalls(tools, calls, complete),
  };
}
