import type { ModelBackend, ModelMessage, ModelToolCall } from '../../models/types';
import type { AgentMessage, AssistantToolCall } from '../run/state';

/** 并发工具的完成顺序可能不同。仅当结果与声明一一对应时，按本地调用 ID 恢复原始顺序。 */
function matchResults(assistant: AgentMessage | undefined, results: AgentMessage[]) {
  if (assistant?.role !== 'assistant') return;
  const calls = assistant.toolCalls ?? (assistant.toolCallId && assistant.toolName
    ? [{ id: assistant.toolCallId, toolName: assistant.toolName, nativeCall: assistant.nativeCall }]
    : []);
  if (!calls.length || calls.length !== results.length) return;
  const byId = new Map(results.map((result) => [result.toolCallId, result]));
  const ordered: AgentMessage[] = [];
  for (const call of calls) {
    const result = byId.get(call.id);
    if (!result || result.runId !== assistant.runId || result.toolName !== call.toolName) return;
    ordered.push(result);
    byId.delete(call.id);
  }
  return { calls, ordered };
}

/** 同一轮中发起整批调用的模型才能接收原生参数和签名。缺少厂商 ID 时使用本地 ID。 */
function matchNativeCalls(
  calls: readonly AssistantToolCall[],
  backend: ModelBackend,
) {
  const ids = new Set<string>();
  const native: (ModelToolCall & { id: string })[] = [];
  for (const { id: localId, toolName, nativeCall } of calls) {
    if (!nativeCall || nativeCall.name !== toolName || nativeCall.sourceModelId !== backend.id ||
      nativeCall.sourceModelKey !== backend.toolHistoryKey) return;
    const id = nativeCall.id ?? localId;
    if (!id || ids.has(id)) return;
    ids.add(id);
    native.push({ ...nativeCall, id });
  }
  return native;
}

/** 整批还原为原生调用和结果。历史缺失或端点变化时，仅保留可见的工具结果摘要。 */
export function buildToolHistory(
  assistant: AgentMessage | undefined,
  results: AgentMessage[],
  runId: string,
  backend: ModelBackend | undefined,
) {
  const matched = matchResults(assistant, results);
  const toolCalls = matched && backend && assistant?.runId === runId
    ? matchNativeCalls(matched.calls, backend)
    : undefined;
  const messages = (matched?.ordered ?? results).map((msg, index): ModelMessage => {
    const call = toolCalls?.[index];
    if (call) {
      return {
        role: 'tool', toolCallId: call.id, name: call.name,
        status: msg.toolStatus ?? 'completed', content: msg.content,
      };
    }
    return {
      role: 'user',
      content: `[tool_result name=${msg.toolName ?? 'unknown'} id=${msg.toolCallId ?? ''} status=${msg.toolStatus ?? 'unknown'}]\n${msg.content}`,
    };
  });
  return { toolCalls, messages };
}
