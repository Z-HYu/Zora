import { t } from '../../i18n/locale';
import { eventRepository, toolCallRepository } from '../../database/repository';
import { effectiveRisk } from '../../skills/runtime';
import type { RunnerContext } from '../run/runner-context';
import type { RunState, ToolCallRequest } from '../run/state';
import { runStore } from '../run/store';

/** 事件仅发布可见正文和本地调用标识，原生调用信息留在本轮消息里供模型续写。 */
export async function finishAssistant(
  runtime: RunnerContext,
  state: RunState,
  id: string,
  parentId?: string,
  calls: ToolCallRequest[] = [],
): Promise<string> {
  const reply = eventRepository.getOpenAssistantReply(state.id);
  if (reply?.id !== id) throw new Error(t('agent.noMessage'));
  const single = calls.length === 1 ? calls[0] : undefined;
  const fields = single ? { tool_call_id: single.id, tool_name: single.toolName } : {};
  await runtime.emit(state, 'message.completed', {
    message_id: id, role: 'assistant', ...fields,
  }, 'agent', parentId, {
    // 同一事务保存整批。即使第一项就需要审批或暂停，后面的调用也不会丢失。
    persist: () => {
      calls.forEach((call, index) => {
        toolCallRepository.addToolCall(
          call.id, state.id, id, call.toolName, call.input, effectiveRisk(state, call),
          call.skillId, state.skillActivationId, call.nativeCall, index,
        );
      });
    },
    apply: () => {
      runStore.addMessage(state.id, {
        id,
        role: 'assistant',
        content: reply.text,
        toolCallId: single?.id,
        toolName: single?.toolName,
        nativeCall: single?.nativeCall,
        toolCalls: calls.length ? calls.map(({ id, toolName, nativeCall }) => ({ id, toolName, nativeCall })) : undefined,
        createdAt: Date.now(),
      });
      if (calls.length) {
        state.pendingBatch = { assistantMessageId: id, calls };
        state.counters.toolCalls += calls.length;
      }
    },
  });
  return reply.text;
}
