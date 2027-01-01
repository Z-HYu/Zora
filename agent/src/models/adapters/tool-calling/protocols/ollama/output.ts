import type { ModelToolCall, ModelToolDefinition } from '../../../../types';
import type { ToolCallParser } from '../../types';
import { asRecord } from '../../utils/arguments';
import { finishCalls, invalidCall, readCall } from '../../utils/validation';

/** 依序收集 Ollama 在同一帧或多个 NDJSON 帧中返回的调用，按声明顺序匹配同名工具。 */
export function createParser(tools: readonly ModelToolDefinition[]): ToolCallParser {
  const calls: ModelToolCall[] = [];
  let complete = false;
  return {
    accept(data) {
      const items = asRecord(data['message'])?.['tool_calls'];
      if (items != null) {
        if (!Array.isArray(items) || complete) invalidCall();
        for (const value of items) {
          const item = asRecord(value);
          const fn = asRecord(item?.['function']);
          if (!fn) invalidCall();
          calls.push(readCall(item?.['id'], fn['name'], fn['arguments']));
        }
      }
      if (data['done'] === true) {
        if (calls.length && data['done_reason'] && data['done_reason'] !== 'stop') invalidCall();
        complete = true;
      }
    },
    finish: () => finishCalls(tools, calls, complete),
  };
}
