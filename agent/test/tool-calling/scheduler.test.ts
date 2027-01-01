import { expect, spyOn, test } from 'bun:test';
import { toolRegistry } from '../../src/tools/registry';
import { eventRepository } from '../../src/database/repository';
import { batchRun, read, shell } from './fixtures/batch-run';

test('同时最多执行四个独立读取，审批是执行边界，审批后的读取不能提前', async () => {
  const fixture = batchRun([...Array.from({ length: 5 }, (_, i) => read(String(i))), shell('barrier'), read('after')]);
  const { runner, state } = fixture;
  let active = 0;
  let peak = 0;
  const order: string[] = [];
  const file = spyOn(toolRegistry.getTool('file_read')!, 'execute').mockImplementation(async ({ path }) => {
    active++;
    peak = Math.max(peak, active);
    order.push(path);
    await Bun.sleep(10);
    active--;
    return { content: path };
  });
  const command = spyOn(toolRegistry.getTool('shell_run')!, 'execute').mockImplementation(async () => {
    order.push('shell');
    return { exitCode: 0 };
  });
  try {
    await runner.startRun(state.id);
    expect(peak).toBe(4);
    expect(active).toBe(0);
    expect(state.status).toBe('waiting_for_approval');
    expect(order).toEqual(['0', '1', '2', '3', '4']);
    await runner.resolveApproval(state.pendingApprovalId!, 'approved');
    expect(order.slice(-2)).toEqual(['shell', 'after']);
    expect(state.status).toBe('completed');
  } finally {
    command.mockRestore();
    file.mockRestore();
    fixture.dispose();
  }
});

test('并发中已有工具完成仍禁止暂停，取消后中断其他执行并关闭所有活动卡片', async () => {
  const fixture = batchRun([read('fast'), read('slow-1'), read('slow-2'), shell('never')]);
  const { runner, state, seen, events } = fixture;
  const aborted: string[] = [];
  let pauseRejected = false;
  const file = spyOn(toolRegistry.getTool('file_read')!, 'execute').mockImplementation(async ({ path }, signal) => {
    if (path === 'fast') return { content: path };
    await new Promise<void>((resolve) => {
      signal!.addEventListener('abort', () => {
        aborted.push(path);
        resolve();
      }, { once: true });
    });
    return { content: path };
  });
  events.subscribe(async (event) => {
    if (event.type !== 'tool.completed') return;
    try {
      await runner.pauseRun(state.id);
    } catch {
      pauseRejected = true;
    }
    await runner.cancelRun(state.id);
  });
  try {
    await runner.startRun(state.id);
    expect(pauseRejected).toBe(true);
    expect(state.status).toBe('cancelled');
    expect(aborted.sort()).toEqual(['slow-1', 'slow-2']);
    expect(eventRepository.openToolSurfaces(state.id)).toEqual([]);
    expect(seen.filter((e) => e.type === 'tool.completed')).toHaveLength(1);
    expect(seen.some((e) => e.type === 'approval.requested')).toBe(false);
    expect(seen.at(-1)?.type).toBe('run.cancelled');
  } finally {
    file.mockRestore();
    fixture.dispose();
  }
});
