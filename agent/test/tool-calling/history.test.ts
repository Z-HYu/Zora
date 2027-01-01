import { expect, test } from 'bun:test';
import { estimateMessagesTokens, estimateTokens } from '../../src/agent/context/compactor';
import { contextBuilder, ContextBudgetExceededError } from '../../src/agent/context/context-builder';
import type { AgentMessage } from '../../src/agent/run/state';
import { RunStore, threadStore } from '../../src/agent/run/store';
import { DEFAULT_CAPABILITY } from '../../src/models/capability';
import { OpenAICompatibleBackend } from '../../src/models/openai';
import { buildInferencePolicy } from '../../src/models/policy';

const backend = new OpenAICompatibleBackend('test', 'Test', 'https://chat.invalid/v1', '', 'demo', 'openai');
const policy = buildInferencePolicy(
  { intent: 'execution', complexity: 'simple', toolNames: ['file_read'] },
  { ...DEFAULT_CAPABILITY, supportToolCalling: true },
);
const options = { backend, enableMemoryRecall: false, contextWindow: 4096 };

test('预算计入工具声明与签名，裁剪结果时仍完整保留调用，签名过大时在发请求前停止', () => {
  const store = new RunStore();
  const state = store.create({ modelId: backend.id, input: [{ type: 'text', text: '读取文件' }] });
  try {
    const metadata = { toolName: 'file_read', toolCallId: 'local', createdAt: Date.now() };
    const nativeCall = {
      id: 'vendor', name: 'file_read', arguments: { path: 'demo.txt' }, thoughtSignature: 's'.repeat(1600),
      sourceModelId: backend.id, sourceModelKey: backend.toolHistoryKey,
    };
    store.addMessage(state.id, { ...metadata, role: 'assistant', id: 'call', content: '', nativeCall });
    store.addMessage(state.id, {
      ...metadata, role: 'tool', id: 'result', content: '文件正文'.repeat(2000), toolStatus: 'completed',
    });
    const ctx = contextBuilder.build(state, policy, options);
    const pair = ctx.messages.slice(-2);
    expect(pair).toMatchObject([
      { role: 'assistant', content: '', toolCalls: [nativeCall] },
      { role: 'tool', toolCallId: 'vendor', status: 'completed' },
    ]);
    expect(ctx.budget.estimatedTokens).toBeLessThanOrEqual(4096 - 512);
    expect(ctx.budget.estimatedTokens).toBe(
      estimateMessagesTokens(ctx.messages) + estimateTokens(JSON.stringify(ctx.toolCalling.definitions)),
    );
    expect(estimateMessagesTokens([pair[0]!])).toBeGreaterThan(estimateTokens(nativeCall.thoughtSignature));
    expect(JSON.stringify(ctx.compactionArchivedBatch ?? [])).not.toContain('thoughtSignature');
    nativeCall.thoughtSignature = 's'.repeat(20000);
    expect(() => contextBuilder.build(state, policy, options)).toThrow(ContextBudgetExceededError);
  } finally {
    threadStore.delete(state.threadId);
  }
});

/** 模拟两个同名工具乱序完成，其中第二个工具没有厂商 ID。 */
function batch(runId: string, prefix: string): [AgentMessage, AgentMessage, AgentMessage] {
  const toolName = 'file_read';
  const shared = { createdAt: Date.now(), runId };
  const toolCalls = ['a', 'b'].map((file) => ({
    id: `${prefix}-local-${file}`,
    toolName,
    nativeCall: {
      id: file === 'a' ? `${prefix}-vendor-a` : undefined,
      name: toolName,
      arguments: { path: `${file}.md` },
      thoughtSignature: `${prefix}-private-${file}`,
      sourceModelId: backend.id,
      sourceModelKey: backend.toolHistoryKey,
    },
  }));
  return [
    { ...shared, id: prefix, role: 'assistant', content: '', toolCalls },
    {
      ...shared, id: prefix + '-result-b', role: 'tool', toolName, toolCallId: toolCalls[1]!.id,
      content: 'B denied', toolStatus: 'denied',
    },
    {
      ...shared, id: prefix + '-result-a', role: 'tool', toolName, toolCallId: toolCalls[0]!.id,
      content: 'A read', toolStatus: 'completed',
    },
  ];
}

test('同名工具乱序完成时原生和提示词协议均按声明顺序回传，运行历史保留完成顺序', () => {
  const state = new RunStore().create({ modelId: backend.id, input: [] });
  try {
    state.messages = batch(state.id, 'batch');
    const native = contextBuilder.build(state, policy, options);
    expect(native.messages.slice(-3)).toMatchObject([
      {
        role: 'assistant', content: '', toolCalls: [
          { id: 'batch-vendor-a', arguments: { path: 'a.md' }, thoughtSignature: 'batch-private-a' },
          { id: 'batch-local-b', arguments: { path: 'b.md' }, thoughtSignature: 'batch-private-b' },
        ],
      },
      { role: 'tool', toolCallId: 'batch-vendor-a', status: 'completed', content: 'A read' },
      { role: 'tool', toolCallId: 'batch-local-b', status: 'denied', content: 'B denied' },
    ]);
    const prompt = contextBuilder.build(state, { ...policy, capability: DEFAULT_CAPABILITY }, options);
    expect(prompt.messages.at(-2)?.content).toContain('A read');
    expect(prompt.messages.at(-1)?.content).toContain('B denied');
    expect(JSON.stringify(prompt)).not.toContain('batch-private-');
    expect(state.messages.map((msg) => msg.id)).toEqual(['batch', 'batch-result-b', 'batch-result-a']);
  } finally {
    threadStore.delete(state.threadId);
  }
});

test('多调用中任一结果缺失、重复或端点不匹配都禁止回传整批私有字段', () => {
  const state = new RunStore().create({ modelId: backend.id, input: [] });
  try {
    const [call, b, a] = batch(state.id, 'batch');
    const other = structuredClone(call);
    other.toolCalls![1]!.nativeCall!.sourceModelKey = 'other';
    for (const messages of [
      [call, a], [call, a, { ...b, toolCallId: a.toolCallId }], [other, a, b], batch('other-run', 'other'),
    ]) {
      state.messages = messages;
      const ctx = contextBuilder.build(state, policy, options);
      expect(ctx.messages.some((msg) => msg.role === 'tool' || msg.toolCalls)).toBe(false);
      expect(JSON.stringify(ctx)).not.toContain('-private-');
      expect(JSON.stringify(ctx)).toContain('A read');
    }
  } finally {
    threadStore.delete(state.threadId);
  }
});

test('工具额度用尽时不再声明工具，但最后一批结果仍按原协议回传', () => {
  const state = new RunStore().create({ modelId: backend.id, input: [], budgets: { maxToolCalls: 2 } });
  try {
    state.messages = batch(state.id, 'last');
    state.counters.toolCalls = 2;
    const ctx = contextBuilder.build(state, policy, options);
    expect(ctx.toolCalling.protocol).toBe('none');
    expect(ctx.toolCalling.definitions).toBeUndefined();
    expect(ctx.messages.slice(-3)).toMatchObject([
      { role: 'assistant', toolCalls: [{ id: 'last-vendor-a' }, { id: 'last-local-b' }] },
      { role: 'tool', toolCallId: 'last-vendor-a' },
      { role: 'tool', toolCallId: 'last-local-b' },
    ]);
    const prompt = contextBuilder.build(state, { ...policy, capability: DEFAULT_CAPABILITY }, options);
    expect(prompt.messages.at(-1)?.content).toContain('[tool_result ');
    expect(JSON.stringify(prompt)).not.toContain('last-private-');
    const direct = contextBuilder.buildSimple(state, policy, options);
    expect(direct.messages.some((msg) => msg.role === 'tool')).toBe(false);
    expect(JSON.stringify(direct)).not.toContain('last-private-');
  } finally {
    threadStore.delete(state.threadId);
  }
});

test('压缩边界保留整批结果，不泄露签名或按完成顺序丢掉其他结果', () => {
  const state = new RunStore().create({ modelId: backend.id, input: [] });
  try {
    const [call, b, a] = batch(state.id, 'new');
    b.content += '文字'.repeat(1200);
    a.content += '文字'.repeat(1200);
    state.messages = [
      ...batch(state.id, 'old'),
      { id: 'user', role: 'user', content: '读取新文件', createdAt: Date.now() },
      call, b, a,
    ];
    const tight = { ...options, contextWindow: 2304 };
    const ctx = contextBuilder.build(state, policy, tight);
    expect(ctx.compactionArchivedBatch?.map((msg) => msg.id)).toEqual([
      'old', 'old-result-b', 'old-result-a', 'user',
    ]);
    expect(JSON.stringify(ctx.compactionArchivedBatch)).not.toContain('-private-');
    expect(JSON.stringify(ctx)).not.toContain('old-private-');
    state.compactionSummary = ctx.budget.compaction.summary;
    for (const { messages, budget } of [ctx, contextBuilder.build(state, policy, tight)]) {
      expect(budget.estimatedTokens).toBeLessThanOrEqual(tight.contextWindow - 512);
      expect(messages.slice(-3)).toMatchObject([
        { role: 'assistant', toolCalls: [{ id: 'new-vendor-a' }, { id: 'new-local-b' }] },
        { role: 'tool', toolCallId: 'new-vendor-a', content: expect.stringContaining('A read') },
        { role: 'tool', toolCallId: 'new-local-b', content: expect.stringContaining('B denied') },
      ]);
    }
  } finally {
    threadStore.delete(state.threadId);
  }
});

test('调用与结果无法配对时只保留可见的历史摘要', () => {
  const store = new RunStore();
  const state = store.create({ modelId: backend.id, input: [] });
  try {
    const metadata = { toolName: 'file_read', toolCallId: 'local', createdAt: Date.now() };
    const assistant = {
      ...metadata, role: 'assistant' as const, runId: state.id, id: 'call', content: '',
      nativeCall: {
        id: 'vendor', name: 'file_read', arguments: {}, thoughtSignature: 'private-signature',
        sourceModelId: backend.id, sourceModelKey: backend.toolHistoryKey,
      },
    };
    const result = { ...metadata, role: 'tool' as const, runId: state.id, id: 'result', content: '已读取' };
    for (const mismatch of [{ runId: 'other' }, { toolName: 'other' }, { toolCallId: 'other' }]) {
      state.messages = [assistant, { ...result, ...mismatch }];
      const ctx = contextBuilder.build(state, policy, options);
      expect(ctx.messages.at(-1)?.role).toBe('user');
      expect(ctx.messages.at(-1)?.content).toContain('已读取');
      expect(JSON.stringify(ctx)).not.toContain('private-signature');
    }
    state.messages = [assistant, result];
    const prompt = contextBuilder.build(state, { ...policy, capability: DEFAULT_CAPABILITY }, options);
    expect(prompt.toolCalling.protocol).toBe('prompt');
    expect(prompt.messages.at(-1)?.content).toContain('[tool_result ');
    expect(JSON.stringify(prompt)).not.toContain('private-signature');
  } finally {
    threadStore.delete(state.threadId);
  }
});
