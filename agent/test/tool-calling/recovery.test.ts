import { Database } from 'bun:sqlite';
import { expect, spyOn, test } from 'bun:test';
import { mkdirSync, mkdtempSync } from 'node:fs';
import { join } from 'node:path';
import { contextBuilder } from '../../src/agent/context/context-builder';
import { AgentRunner } from '../../src/agent/runner';
import { runStore, threadStore } from '../../src/agent/run/store';
import { sqlite } from '../../src/database/db';
import {
  approvalRepository,
  eventRepository,
  messageRepository,
  runRepository,
  toolCallRepository,
} from '../../src/database/repository';
import { EventBus } from '../../src/events/bus';
import { DEFAULT_CAPABILITY } from '../../src/models/capability';
import { OpenAICompatibleBackend } from '../../src/models/openai';
import { modelRouter } from '../../src/models/router';
import type { ModelBackend, ModelRequest } from '../../src/models/types';
import { toolRegistry } from '../../src/tools/registry';

test('旧库增加原生调用列时保留已有工具记录，重复初始化不改变结果', () => {
  const home = mkdtempSync(join(process.env['ZORA_HOME']!, 'tool-upgrade-'));
  const directory = join(home, 'users/default/data');
  mkdirSync(directory, { recursive: true });
  const legacy = new Database(join(directory, 'zora.db'));
  legacy.exec(`
    CREATE TABLE threads(id TEXT PRIMARY KEY);
    CREATE TABLE runs(id TEXT PRIMARY KEY, run_seq INTEGER);
    CREATE TABLE tool_calls(id TEXT PRIMARY KEY, input_json TEXT);
    INSERT INTO tool_calls VALUES ('old-call', '{"path":"old.txt"}');
  `);
  legacy.close();
  const result = Bun.spawnSync([process.execPath, '-e', `
    import { initDatabase, sqlite } from './src/database/db';
    initDatabase();
    console.log(JSON.stringify(sqlite.query('SELECT * FROM tool_calls').all()));
  `], {
    cwd: join(import.meta.dir, '../..'),
    env: { ...process.env, ZORA_HOME: home, ZORA_USER: 'default' },
  });
  expect(result.exitCode).toBe(0);
  expect(JSON.parse(result.stdout.toString())).toEqual([
    { id: 'old-call', input_json: '{"path":"old.txt"}', native_call_json: null, call_index: 0 },
  ]);
});

test('暂停恢复按本地调用和所属消息匹配，厂商省略调用标识也能恢复', () => {
  const state = runStore.create({ input: [] });
  try {
    const messageId = crypto.randomUUID();
    const localId = crypto.randomUUID();
    const native = { name: 'file_read', arguments: { path: 'demo' }, sourceModelId: 'demo' };
    messageRepository.addMessage(messageId, state.id, 'assistant', {
      text: '正在读取', tool_call_id: localId, tool_name: native.name,
    });
    toolCallRepository.addToolCall(
      localId, state.id, messageId, native.name, native.arguments, 'low', undefined, undefined, native,
    );
    runStore.setStatus(state.id, 'paused');
    const restored = runStore.hydrateFromDb(state.id)!;
    expect(restored.messages[0]?.nativeCall).toEqual(native);
    for (const mismatch of [
      { id: crypto.randomUUID() },
      { runId: crypto.randomUUID() },
      { toolCallId: crypto.randomUUID() },
    ]) {
      const message = { ...restored.messages[0]!, nativeCall: undefined, ...mismatch };
      toolCallRepository.restoreNativeCalls(state.id, null, [message]);
      expect(message.nativeCall).toBeUndefined();
    }
    runStore.setStatus(state.id, 'cancelled');
    const next = runStore.create({ threadId: state.threadId, modelId: native.sourceModelId, input: [] });
    expect(next.messages.some((m) => m.nativeCall)).toBe(false);
  } finally {
    runStore.deleteThread(state.threadId);
    threadStore.delete(state.threadId);
  }
});

test('恢复待审批的原生调用时仅为同一模型补全助手消息，私有字段不进入公开历史', async () => {
  const call = {
    id: 'private-vendor-id',
    name: 'shell_run',
    arguments: { command: 'echo recovery' },
    thoughtSignature: 'private-signature',
    reasoningContent: 'private-reasoning',
    thinkingBlocks: [{ type: 'redacted_thinking', data: 'private-data' }],
  };
  const requests: ModelRequest[] = [];
  const backend: ModelBackend = {
    id: 'test-endpoint', name: 'Test', type: 'mock', toolHistoryKey: 'original',
    async* generateStream(request) {
      requests.push(request);
      if (requests.length === 1) yield { toolCalls: [call], done: true };
      else yield { text: '已处理', done: true };
    },
  };
  const getBackend = spyOn(modelRouter, 'getBackend').mockReturnValue(backend);
  const getCapability = spyOn(modelRouter, 'getCapability').mockReturnValue({
    ...DEFAULT_CAPABILITY, supportToolCalling: true,
  });
  const events = new EventBus();
  const runner = new AgentRunner({ events });
  const state = runner.createRun({
    modelId: backend.id,
    input: [{ type: 'text', text: 'run echo recovery' }],
  });
  try {
    await runner.startRun(state.id);
    expect(state.status).toBe('waiting_for_approval');
    const localId = state.pendingToolCall!.id;
    expect(localId).not.toBe(call.id);
    const saved = sqlite.query<{ metadata: string | null }, [string]>(
      'SELECT native_call_json AS metadata FROM tool_calls WHERE id = ?',
    );
    const { arguments: _args, name: _name, ...metadata } = call;
    const source = { sourceModelId: backend.id, sourceModelKey: backend.toolHistoryKey };
    expect(JSON.parse(saved.get(localId)!.metadata!)).toEqual({ ...metadata, ...source });
    expect(JSON.stringify([
      threadStore.messages(state.threadId),
      messageRepository.getMessagesForThread(state.threadId),
      eventRepository.getEventsForRun(state.id),
      approvalRepository.getPendingApprovals(),
    ])).not.toContain('private-');

    runStore.delete(state.id);
    runRepository.updateRunModel(state.id, 'different-endpoint');
    expect(runStore.hydrateFromDb(state.id)!.messages.some((m) => m.nativeCall)).toBe(false);
    runRepository.updateRunModel(state.id, backend.id);
    const restored = runStore.hydrateFromDb(state.id)!;
    const assistant = restored.messages.find((m) => m.role === 'assistant' && m.toolCallId === localId);
    expect(assistant?.nativeCall).toEqual({ ...call, ...source });
    expect(restored.pendingToolCall?.id).toBe(localId);
    // 拒绝时暂停在工具结果已落库、模型还未继续的位置，随后丢弃内存中的运行器。
    events.subscribe(async (event) => {
      if (event.type === 'tool.denied') await runner.pauseRun(state.id);
    });
    await runner.resolveApproval(restored.pendingApprovalId!, 'denied');
    expect(restored.status).toBe('paused');
    runStore.delete(state.id);
    const paused = runStore.hydrateFromDb(state.id)!;
    expect(paused.messages.find((m) => m.nativeCall)?.nativeCall).toEqual(assistant?.nativeCall);
    for (const changed of [{ id: 'different-endpoint' }, { toolHistoryKey: 'updated-model' }]) {
      const other = contextBuilder.build(paused, requests[0]!.policy, {
        backend: { ...backend, ...changed },
        enableMemoryRecall: false,
      });
      expect(other.toolCalling.protocol).toBe('native');
      expect(other.messages.some((message) => message.role === 'tool')).toBe(false);
      expect(JSON.stringify(other.messages)).not.toContain('private-');
    }
    const resumed = new AgentRunner({ events: new EventBus() });
    await resumed.resumeRun(state.id);
    expect(paused.status).toBe('completed');
    expect(requests).toHaveLength(2);
    const messages = requests[1]!.messages;
    const index = messages.findIndex((m) => m.role === 'assistant' && m.toolCalls?.[0]?.id === call.id);
    expect(index).toBeGreaterThanOrEqual(0);
    expect(messages[index]).toMatchObject({ role: 'assistant', toolCalls: [call] });
    expect(messages[index + 1]).toMatchObject({
      role: 'tool', name: call.name, toolCallId: call.id, status: 'denied',
    });
    expect(saved.get(localId)!.metadata).toBeNull();
    expect(paused.messages.some((message) => message.nativeCall)).toBe(false);
    expect(JSON.stringify(eventRepository.getEventsForRun(state.id))).not.toContain('private-');
  } finally {
    getBackend.mockRestore();
    getCapability.mockRestore();
    runner.deleteThread(state.threadId);
  }
});

test('同一配置编辑模型或切换接口时，旧的原生调用不再适用', () => {
  const endpoint = 'https://example.invalid/v1';
  const key = (url: string, model: string) =>
    new OpenAICompatibleBackend('same', 'Test', url, 'test-key', model, 'openai').toolHistoryKey;
  const original = key(endpoint, 'demo');
  expect(key(endpoint + '/', 'demo')).toBe(original);
  expect(key(endpoint, 'other')).not.toBe(original);
  expect(key('https://other.invalid/v1', 'demo')).not.toBe(original);
  expect(original).not.toContain(endpoint);
});

test('同名原生工具乱序完成后冷恢复，按模型声明顺序回传且不再执行已完成调用', async () => {
  const calls = ['a.md', 'b.md'].map((path) => ({
    id: 'vendor-' + path, name: 'file_read', arguments: { path }, thoughtSignature: 'private-' + path,
  }));
  const requests: ModelRequest[] = [];
  const backend: ModelBackend = {
    id: 'test-endpoint', name: 'Test', type: 'mock', toolHistoryKey: 'original',
    async* generateStream(request) {
      requests.push(request);
      if (requests.length === 1) yield { toolCalls: calls, done: true };
      else yield { text: '已完成', done: true };
    },
  };
  const getBackend = spyOn(modelRouter, 'getBackend').mockReturnValue(backend);
  const getCapability = spyOn(modelRouter, 'getCapability').mockReturnValue({
    ...DEFAULT_CAPABILITY, supportToolCalling: true,
  });
  // 第二项写入结果后才允许第一项完成。超时仅防止调度回归时测试挂起。
  let release!: () => void;
  const secondCompleted = new Promise<void>((resolve) => { release = resolve; });
  const timeout = setTimeout(release, 2000);
  const execute = spyOn(toolRegistry.getTool('file_read')!, 'execute').mockImplementation(async ({ path }) => {
    if (path === 'a.md') await secondCompleted;
    return { content: 'body-' + path };
  });
  const events = new EventBus();
  const runner = new AgentRunner({ events });
  const state = runner.createRun({ modelId: backend.id, input: [{ type: 'text', text: 'read a.md b.md' }] });
  let completed = 0;
  events.subscribe(async (event) => {
    if (event.type !== 'tool.completed') return;
    if (++completed === 1) release();
    else await runner.pauseRun(state.id);
  });
  try {
    await runner.startRun(state.id);
    expect(state.status).toBe('paused');
    expect(requests).toHaveLength(1);
    runStore.delete(state.id);
    const restored = runStore.hydrateFromDb(state.id)!;
    const assistant = restored.messages.find((message) => message.role === 'assistant');
    expect(assistant?.toolCalls?.map((item) => item.nativeCall?.id)).toEqual(calls.map((call) => call.id));
    const results = restored.messages.filter((message) => message.role === 'tool');
    expect(results.map((result) => result.content)).toEqual([
      expect.stringContaining('body-b.md'), expect.stringContaining('body-a.md'),
    ]);
    expect(restored.pendingBatch).toBeUndefined();
    expect(JSON.stringify(threadStore.messages(state.threadId))).not.toContain('private-');
    await new AgentRunner({ events: new EventBus() }).resumeRun(state.id);
    expect(restored.status).toBe('completed');
    expect(execute).toHaveBeenCalledTimes(2);
    expect(requests).toHaveLength(2);
    expect(requests[1]!.messages.slice(-3)).toMatchObject([
      { role: 'assistant', toolCalls: calls },
      { role: 'tool', toolCallId: calls[0]!.id, content: expect.stringContaining('body-a.md') },
      { role: 'tool', toolCallId: calls[1]!.id, content: expect.stringContaining('body-b.md') },
    ]);
    expect(JSON.stringify(restored.messages)).not.toContain('private-');
  } finally {
    clearTimeout(timeout);
    execute.mockRestore();
    getBackend.mockRestore();
    getCapability.mockRestore();
    runner.deleteThread(state.threadId);
  }
});
