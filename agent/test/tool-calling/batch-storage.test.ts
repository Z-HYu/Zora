import { expect, test } from 'bun:test';
import { sqlite } from '../../src/database/db';
import {
  approvalRepository, eventRepository, messageRepository, runRepository, threadRepository, toolCallRepository,
} from '../../src/database/repository';
import { EventBus } from '../../src/events/bus';
import { toolSurface, toolUpdate } from '../../src/events/surfaces';

function createTurn() {
  const threadId = crypto.randomUUID();
  const runId = crypto.randomUUID();
  threadRepository.createThread(threadId, '批次存储测试');
  runRepository.createRun(runId, threadId, 'local', [], 'model', 'local_only', 'zh', 8);
  return { runId, threadId };
}

test('纯工具消息在第一条调用发布前即可恢复，参数帧与私有签名按调用独立保存', async () => {
  const turn = createTurn();
  const { runId, threadId } = turn;
  const bus = new EventBus();
  const message = { message_id: crypto.randomUUID(), role: 'assistant' };
  const name = 'file_read';
  const ids = [crypto.randomUUID(), crypto.randomUUID(), crypto.randomUUID()];
  const input = (i: number) => ({ path: `file-${i}` });
  const native = (i: number) => ({
    id: `vendor-${i}`, sourceModelId: 'model', name, arguments: input(i), thoughtSignature: `signature-${i}`,
  });
  const pending = () => toolCallRepository.getPendingBatch(runId);
  const history = () => messageRepository.getMessagesForRun(runId);
  const restore = (modelId = 'model') => {
    const messages = history();
    toolCallRepository.restoreNativeCalls(runId, modelId, messages);
    return messages[0]!;
  };
  const expected = ids.map((id, i) => ({ id, toolName: name, nativeCall: native(i) }));
  try {
    await bus.publish('run.started', {}, turn);
    await bus.publish('message.started', message, turn);
    await bus.publish('message.completed', message, {
      ...turn,
      transition: {
        persist: () => {
          // 插入顺序和声明顺序不同，恢复时只能依赖 call_index。
          for (const i of [2, 0, 1]) {
            toolCallRepository.addToolCall(
              ids[i]!, runId, message.message_id, name, input(i), 'low', undefined, undefined, native(i), i,
            );
          }
        },
      },
    });
    expect(runRepository.getRun(runId)?.maxToolCalls).toBe(8);
    expect(toolCallRepository.countForRun(runId)).toBe(3);
    expect(pending()?.assistantMessageId).toBe(message.message_id);
    expect(pending()?.calls.map((call) => call.id)).toEqual(ids);
    expect(pending()?.calls.every((call) => !call.requested)).toBe(true);
    expect(history()).toMatchObject([{ id: message.message_id, role: 'assistant', content: '' }]);
    expect(restore().toolCalls).toEqual(expected);
    expect(restore('another').toolCalls?.some((call) => call.nativeCall)).toBe(false);
    expect(JSON.stringify(messageRepository.pageForThread(threadId, 10))).not.toContain('file-');

    for (const [i, id] of ids.entries()) {
      await bus.publish('tool.requested', { ...message, tool_call_id: id, tool_name: name }, {
        ...turn, transition: { persist: () => { toolCallRepository.markRequested(id); } },
      });
      const progress = () => pending()!.calls[i]!;
      expect(progress().requested).toBe(true);
      expect(progress().argumentsState).toBeUndefined();
      await bus.publish('tool.args_delta', { tool_call_id: id, delta: JSON.stringify(input(i)) }, turn);
      expect(progress().argumentsState).toBe('sent');
      await bus.publish('tool.arguments_completed', { tool_call_id: id }, turn);
      expect(progress().argumentsState).toBe('completed');
      expect(restore().toolCalls).toEqual(expected);
      expect(toolCallRepository.markRequested(id)).toBe(false);
      if (i === 0) {
        expect(history()[0]?.toolCallId).toBe(id);
        expect(JSON.stringify(messageRepository.pageForThread(threadId, 10))).not.toContain('file-1');
      }
    }
    const [assistant] = history();
    expect(assistant?.toolCallId).toBeUndefined();
    expect(assistant?.toolCalls).toEqual(ids.map((id) => ({ id, toolName: name })));
    const mismatched = { ...assistant!, toolCalls: [{ id: crypto.randomUUID(), toolName: name }] };
    toolCallRepository.restoreNativeCalls(runId, 'model', [mismatched]);
    expect(JSON.stringify(mismatched)).not.toContain('signature-');
    const publicData = [history(), messageRepository.pageForThread(threadId, 10), eventRepository.getEventsForRun(runId)];
    expect(JSON.stringify(publicData)).not.toContain('signature-');
    expect(JSON.stringify(publicData)).not.toContain('vendor-');

    for (const id of ids) {
      toolCallRepository.markToolCallRunning(id);
      await bus.publish('activity.snapshot', toolSurface(id, name), turn);
    }
    await bus.publish('activity.delta', toolUpdate(ids[1]!, 'completed'), turn);
    toolCallRepository.completeToolCall(ids[1]!, {}, 'completed');
    expect(eventRepository.openToolSurfaces(runId)).toEqual([ids[0]!, ids[2]!]);
    for (const id of eventRepository.openToolSurfaces(runId)) {
      await bus.publish('activity.delta', toolUpdate(id, 'cancelled'), turn);
    }
    expect(eventRepository.openToolSurfaces(runId)).toEqual([]);
    toolCallRepository.cancelOpenForRun(runId);
    await bus.publish('run.cancelled', {}, {
      ...turn, transition: { persist: () => runRepository.updateRunStatus(runId, 'cancelled') },
    });
    expect(history()[0]?.toolCalls).toEqual(assistant?.toolCalls);
    expect(restore().toolCalls?.some((call) => call.nativeCall)).toBe(false);
    expect(pending()).toBeUndefined();
  } finally {
    threadRepository.deleteThread(threadId);
  }
});

test('待恢复批次不重复派发审批中、已批准、执行中、已结束或本地用户触发的调用', () => {
  const { runId, threadId } = createTurn();
  const user = crypto.randomUUID();
  const assistant = crypto.randomUUID();
  const ids = Array.from({ length: 6 }, () => crypto.randomUUID());
  const states = () => sqlite.query<{ status: string }, [string]>(
    'SELECT status FROM tool_calls WHERE message_id = ? ORDER BY call_index',
  ).all(assistant).map((row) => row.status);
  try {
    messageRepository.addMessage(user, runId, 'user', { text: '读取文件' });
    toolCallRepository.addToolCall(crypto.randomUUID(), runId, user, 'file_read', {}, 'low');
    expect(toolCallRepository.getPendingBatch(runId)).toBeUndefined();
    messageRepository.addMessage(assistant, runId, 'assistant', { text: '处理中' });
    for (const [i, id] of ids.entries()) {
      toolCallRepository.addToolCall(id, runId, assistant, 'file_read', { i }, 'low', undefined, undefined, undefined, i);
      if (i !== 5) expect(toolCallRepository.markRequested(id)).toBe(true);
    }
    toolCallRepository.markToolCallRunning(ids[0]!);
    toolCallRepository.completeToolCall(ids[0]!, {}, 'completed');
    toolCallRepository.markToolCallRunning(ids[1]!);
    for (const i of [2, 3]) {
      const approval = crypto.randomUUID();
      approvalRepository.addApproval(approval, runId, ids[i]!, '审批测试', {});
      if (i === 3) approvalRepository.resolveApproval(approval, 'approved');
    }
    expect(() => toolCallRepository.markToolCallRunning(ids[0]!)).toThrow();
    expect(() => toolCallRepository.markToolCallRunning(ids[1]!)).toThrow();
    expect(() => toolCallRepository.markToolCallRunning(ids[5]!)).toThrow();
    expect(toolCallRepository.getPendingBatch(runId)?.calls).toMatchObject([
      { id: ids[4], requested: true, input: { i: 4 }, riskHint: 'low' },
      { id: ids[5], requested: false, input: { i: 5 }, riskHint: 'low' },
    ]);
    expect(toolCallRepository.getPendingApprovalForRun(runId)?.toolCall.id).toBe(ids[2]);
    expect(toolCallRepository.getApprovedPendingToolCallForRun(runId)?.id).toBe(ids[3]);
    runRepository.updateRunStatus(runId, 'failed');
    expect(states()).toEqual(['completed', 'running', 'cancelled', 'cancelled', 'cancelled', 'cancelled']);
    expect(toolCallRepository.getPendingBatch(runId)).toBeUndefined();
    expect(approvalRepository.getPendingApprovals().some((item) => item.runId === runId)).toBe(false);
  } finally {
    threadRepository.deleteThread(threadId);
  }
});
