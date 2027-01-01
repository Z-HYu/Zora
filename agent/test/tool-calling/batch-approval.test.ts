import { expect, spyOn, test } from 'bun:test';
import { toolRegistry } from '../../src/tools/registry';
import { sqlite } from '../../src/database/db';
import { batchRun, read, shell } from './fixtures/batch-run';

test('同一批先读后审批，冷恢复后逐项拒绝或批准，后续独立调用继续且不重复执行', async () => {
  const fixture = batchRun([read('a'), shell('skip'), shell('accept'), read('b')], { maxToolCalls: 4 });
  const order: string[] = [];
  const file = spyOn(toolRegistry.getTool('file_read')!, 'execute').mockImplementation(async ({ path }) => {
    order.push(path);
    return { content: '读取' + path };
  });
  const command = spyOn(toolRegistry.getTool('shell_run')!, 'execute').mockImplementation(async ({ command }) => {
    order.push(command);
    return { exitCode: 0, stdout: '已执行' };
  });
  try {
    const { runner, state, requests, seen } = fixture;
    await runner.startRun(state.id);
    expect(state.status).toBe('waiting_for_approval');
    expect(order).toEqual(['a']);
    expect(requests()).toHaveLength(2);
    expect(state.pendingBatch?.calls).toHaveLength(2);
    const rows = () => sqlite.query(
      'SELECT message_id AS id, status FROM tool_calls WHERE run_id = ? ORDER BY call_index',
    ).all(state.id) as { id: string; status: string }[];
    expect(rows().map((row) => row.status)).toEqual(['completed', 'requested', 'queued', 'queued']);
    expect(new Set(rows().map((row) => row.id)).size).toBe(1);
    expect(rows()[0]?.id).toBe(state.messages.find((message) => message.role === 'assistant')?.id);
    const first = fixture.reload();
    expect(first.state.budgets.maxToolCalls).toBe(4);
    expect(first.state.counters.toolCalls).toBe(4);
    const firstApprovalId = first.state.pendingApprovalId!;
    await first.runner.resolveApproval(firstApprovalId, 'denied');
    expect(first.state.status).toBe('waiting_for_approval');
    expect(first.state.pendingApprovalId).not.toBe(firstApprovalId);
    expect(first.state.pendingToolCall?.input).toEqual({ command: 'accept' });
    expect(order).toEqual(['a']);
    expect(requests()).toHaveLength(2);
    const second = fixture.reload();
    await second.runner.resolveApproval(second.state.pendingApprovalId!, 'approved');
    expect(second.state.status).toBe('completed');
    expect(order).toEqual(['a', 'accept', 'b']);
    expect(rows().map((row) => row.status)).toEqual(['completed', 'denied', 'completed', 'completed']);
    expect(seen.filter((e) => e.type === 'tool.requested')).toHaveLength(4);
    expect(seen.filter((e) => e.type === 'approval.requested')).toHaveLength(2);
    expect(requests()).toHaveLength(3);
    const followup = requests()[2];
    expect(followup.tools).toBeUndefined();
    const [assistant, ...results] = followup.messages.slice(-5);
    expect(assistant.tool_calls).toHaveLength(4);
    expect(results.map((m: { tool_call_id: string }) => m.tool_call_id))
      .toEqual(['vendor-0', 'vendor-1', 'vendor-2', 'vendor-3']);
    expect(JSON.parse(results[1].content).status).toBe('denied');
  } finally {
    command.mockRestore();
    file.mockRestore();
    fixture.dispose();
  }
});

test('等待审批时取消整批，尚未执行的工具都不会启动', async () => {
  const fixture = batchRun([shell('no'), read('no')]);
  const { runner, state, seen } = fixture;
  try {
    await runner.startRun(state.id);
    expect(state.status).toBe('waiting_for_approval');
    await runner.cancelRun(state.id);
    expect(state.pendingBatch).toBeUndefined();
    expect(seen.some((e) => e.type === 'tool.started')).toBe(false);
    const rows = sqlite.query('SELECT status FROM tool_calls WHERE run_id = ?').all(state.id);
    expect(rows).toEqual([{ status: 'cancelled' }, { status: 'cancelled' }]);
  } finally {
    fixture.dispose();
  }
});
