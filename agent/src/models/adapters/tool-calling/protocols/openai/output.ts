import type { ModelProvider } from '../../../../capability';
import type { ModelToolCall, ModelToolDefinition } from '../../../../types';
import type { ToolCallParser } from '../../types';
import { asRecord } from '../../utils/arguments';
import { finishCalls, invalidCall, readCall } from '../../utils/validation';

/** 按首个候选中的调用索引分别合并名称、参数与签名，允许不同调用分片交错到达。 */
export function createParser(tools: readonly ModelToolDefinition[], provider?: ModelProvider): ToolCallParser {
  const byIndex = new Map<number, ModelToolCall>();
  let complete = false;
  let reasoning: string | undefined;

  function append(index: number, item: Record<string, unknown>): void {
    if ((item['type'] ?? 'function') !== 'function' || complete) invalidCall();
    const id = item['id'];
    let call = byIndex.get(index);
    if (!call) {
      call = readCall(id, '', '');
      byIndex.set(index, call);
    }
    if (id != null && typeof id !== 'string') invalidCall();
    if (id) {
      if (call.id && id !== call.id) invalidCall();
      call.id = id;
    }

    const google = asRecord(asRecord(item['extra_content'])?.['google']);
    const signature = google?.['thought_signature'];
    if (typeof signature === 'string' && signature) {
      if (call.thoughtSignature && signature !== call.thoughtSignature) invalidCall();
      call.thoughtSignature = signature;
    }
    const fn = asRecord(item['function']);
    // 兼容端点可能先返回调用标识，函数名称和参数分散到后续帧。
    if (!fn) {
      if (item['function'] != null || (!id && !signature)) invalidCall();
      return;
    }
    const name = fn['name'];
    if (name != null && name !== call.name) {
      if (typeof name !== 'string') invalidCall();
      if (call.arguments && name) invalidCall();
      call.name += name;
    }
    const fragment = fn['arguments'];
    if (fragment == null) return;
    if (typeof call.arguments !== 'string') invalidCall();
    if (typeof fragment === 'string') call.arguments += fragment;
    else if (!call.arguments && asRecord(fragment)) call.arguments = fragment;
    else invalidCall();
  }

  return {
    accept(data) {
      const choices = data['choices'];
      const choice = Array.isArray(choices) ? asRecord(choices[0]) : undefined;
      if (!choice || (choice['index'] ?? 0) !== 0) return;
      const delta = asRecord(choice['delta']);
      const part = delta?.['reasoning_content'];
      if ((provider === 'deepseek' || provider === 'moonshot') && typeof part === 'string') {
        reasoning = (reasoning ?? '') + part;
      }
      const items = delta?.['tool_calls'];
      if (items != null) {
        if (!Array.isArray(items)) invalidCall();
        // 部分兼容端点一次返回无索引的完整数组。多调用分片缺少索引时不能推断归属。
        const implicit = !byIndex.size || (items.length === 1 && byIndex.size === 1 && byIndex.has(0));
        const seen = new Set<number>();
        for (const [position, value] of items.entries()) {
          const item = asRecord(value) ?? invalidCall();
          const index = item['index'] ?? (implicit ? position : undefined);
          if (typeof index !== 'number' || !Number.isSafeInteger(index) || index < 0 || seen.has(index)) invalidCall();
          seen.add(index);
          append(index, item);
        }
      }
      const reason = choice['finish_reason'];
      if (reason === 'tool_calls' && !byIndex.size) invalidCall();
      if (reason) {
        if (byIndex.size && reason !== 'tool_calls' && reason !== 'stop') invalidCall();
        complete = true;
      }
    },
    finish(receivedDone = false) {
      // 只接受从零开始的连续索引。中间缺项时整批拒绝，避免执行部分请求。
      const calls = Array.from({ length: byIndex.size }, (_, index) => byIndex.get(index) ?? invalidCall());
      if (calls[0] && reasoning !== undefined) calls[0].reasoningContent = reasoning;
      return finishCalls(tools, calls, complete || receivedDone);
    },
  };
}
