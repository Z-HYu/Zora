import { expect, spyOn, test } from 'bun:test';
import { toolRegistry } from '../../src/tools/registry';
import { toolCallRepository } from '../../src/database/repository';
import { batchRun, read, shell } from './fixtures/batch-run';

for (const native of [true, false]) {
  test(`${native ? '原生' : '提示词'}协议同批成功和失败独立，模型一次收到全部结果`, async () => {
    const fixture = batchRun([read('missing'), read('ok')], { native });
    const { runner, state, seen, requests } = fixture;
    const file = spyOn(toolRegistry.getTool('file_read')!, 'execute').mockImplementation(async ({ path }) => {
      if (path === 'missing') throw new Error('not found');
      return { content: 'file body' };
    });
    try {
      await runner.startRun(state.id);
      expect(state.status).toBe('completed');
      expect(state.counters.toolCalls).toBe(2);
      expect(file).toHaveBeenCalledTimes(2);
      expect(requests()).toHaveLength(3);
      expect(seen.filter((e) => e.type === 'tool.failed')).toHaveLength(1);
      expect(seen.filter((e) => e.type === 'tool.completed')).toHaveLength(1);
      const [assistant, failure, success] = requests()[2].messages.slice(-3);
      expect(assistant.role).toBe('assistant');
      if (native) {
        expect(assistant.tool_calls).toHaveLength(2);
        expect(failure.tool_call_id).toBe('vendor-0');
        expect(success.tool_call_id).toBe('vendor-1');
        expect(JSON.parse(failure.content).status).toBe('failed');
      } else {
        expect(failure.content).toContain('status=failed');
        expect(success.content).toContain('status=completed');
      }
      expect(failure.content).toContain('not found');
      expect(success.content).toContain('file body');
    } finally {
      file.mockRestore();
      fixture.dispose();
    }
  });

  test(`${native ? '原生' : '提示词'}协议出现越权调用或总数超出预算时不执行任何一项`, async () => {
    for (const options of [{ allowed: ['file_read'] }, { maxToolCalls: 1 }]) {
      const fixture = batchRun([read('skip'), shell('skip')], { native, ...options });
      const { runner, state, seen } = fixture;
      try {
        await runner.startRun(state.id);
        expect(state.status).toBe('failed');
        expect(state.counters.toolCalls).toBe(0);
        expect(toolCallRepository.countForRun(state.id)).toBe(0);
        expect(seen.some((event) => event.type.startsWith('tool.'))).toBe(false);
      } finally {
        fixture.dispose();
      }
    }
  });
}

for (const stage of ['message.completed', 'tool.requested', 'tool.args_delta', 'tool.arguments_completed']) {
  test(`暂停在 ${stage} 后冷恢复，不丢失队列、不重复发布参数`, async () => {
    const fixture = batchRun([read('left'), read('right')]);
    const { runner, state, seen, events } = fixture;
    const file = spyOn(toolRegistry.getTool('file_read')!, 'execute').mockResolvedValue({ content: 'body' });
    let paused = false;
    events.subscribe(async (event) => {
      if (event.type !== stage || paused || event.payload.role === 'user') return;
      paused = true;
      await runner.pauseRun(state.id);
    });
    try {
      await runner.startRun(state.id);
      expect(state.status).toBe('paused');
      expect(file).not.toHaveBeenCalled();
      const resumed = fixture.reload();
      expect(resumed.state.pendingBatch?.calls).toHaveLength(2);
      await resumed.runner.resumeRun(state.id);
      expect(resumed.state.status).toBe('completed');
      expect(file).toHaveBeenCalledTimes(2);
      for (const type of ['tool.requested', 'tool.args_delta', 'tool.arguments_completed', 'tool.started', 'tool.completed']) {
        const ids = seen.filter((event) => event.type === type).map((event) => event.payload.tool_call_id);
        expect(ids).toHaveLength(2);
        expect(new Set(ids).size).toBe(2);
      }
      expect(fixture.requests()[2].messages.slice(-3)[0].tool_calls).toHaveLength(2);
    } finally {
      file.mockRestore();
      fixture.dispose();
    }
  });
}
