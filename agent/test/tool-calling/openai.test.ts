import { expect, test } from 'bun:test';
import { buildToolCalls, buildToolResult } from '../../src/models/adapters/tool-calling/protocols/openai/input';
import { createParser } from '../../src/models/adapters/tool-calling/protocols/openai/output';

const name = 'file_read';
const tools = [{ name, description: '读取文件', inputSchema: { type: 'object' } }];
const frame = (delta: object, finish_reason?: string) => ({ choices: [{ index: 0, delta, finish_reason }] });
const first = { index: 0, id: 'call-1', type: 'function', function: { name, arguments: '{"path":' } };
const last = { index: 0, function: { arguments: '"a.md"}' } };

test('仅为需要回传推理内容的工具调用保留原始分片', () => {
  for (const provider of ['deepseek', 'moonshot', 'openai'] as const) {
    const parser = createParser(tools, provider);
    parser.accept(frame({ reasoning_content: '先', content: '正文' }));
    parser.accept(frame({ reasoning_content: '读取', tool_calls: [first] }));
    parser.accept(frame({ tool_calls: [last] }, 'tool_calls'));
    parser.accept({ choices: [], usage: {} });
    const result = parser.finish();
    expect(result).toEqual([{
      id: 'call-1', name, arguments: { path: 'a.md' },
      ...(provider === 'openai' ? {} : { reasoningContent: '先读取' }),
    }]);
    expect(buildToolCalls(result, '正文')).toEqual({
      role: 'assistant',
      content: '正文',
      tool_calls: [{ id: first.id, type: 'function', function: { name, arguments: '{"path":"a.md"}' } }],
      ...(provider === 'openai' ? {} : { reasoning_content: '先读取' }),
    });
  }
});

test('OpenAI 用调用标识匹配结果，错误和拒绝按 JSON 字符串回传', () => {
  const content = '读取结果';
  for (const status of ['completed', 'failed', 'denied'] as const) {
    expect(buildToolResult({ role: 'tool', toolCallId: first.id, name, status, content })).toEqual({
      role: 'tool',
      tool_call_id: first.id,
      content: status === 'completed' ? content : JSON.stringify({ status, error: content }),
    });
  }
});

test('Gemini 兼容端点保留调用签名，下一次请求不继承签名', () => {
  const parser = createParser(tools, 'gemini');
  const extra_content = { google: { thought_signature: 'sig' } };
  parser.accept(frame({ tool_calls: [{ ...first, extra_content }] }));
  parser.accept(frame({ tool_calls: [last] }));
  const result = parser.finish(true);
  expect(result).toEqual([{ id: 'call-1', name, arguments: { path: 'a.md' }, thoughtSignature: 'sig' }]);
  expect(buildToolCalls(result, '')).toMatchObject({ content: null, tool_calls: [{ extra_content }] });
  const next = createParser(tools, 'gemini');
  next.accept(frame({ tool_calls: [first] }));
  next.accept(frame({ tool_calls: [last] }));
  expect(next.finish(true)[0]).not.toHaveProperty('thoughtSignature');
});

test('按索引合并交错的调用，保留每项签名和一次消息级推理', () => {
  const parser = createParser(tools, 'deepseek');
  const extra_content = { google: { thought_signature: 'sig-2' } };
  const second = { ...first, index: 1, id: 'call-2', extra_content };
  parser.accept(frame({ reasoning_content: '查询', tool_calls: [second, first] }));
  parser.accept(frame({ tool_calls: [{ index: 1, function: { arguments: '"b.md"}' } }] }));
  parser.accept(frame({ tool_calls: [last] }, 'tool_calls'));
  const calls = parser.finish();
  expect(calls).toEqual([
    { id: first.id, name, arguments: { path: 'a.md' }, reasoningContent: '查询' },
    { id: second.id, name, arguments: { path: 'b.md' }, thoughtSignature: 'sig-2' },
  ]);
  expect(buildToolCalls(calls, '正文')).toEqual({
    role: 'assistant', content: '正文', reasoning_content: '查询',
    tool_calls: [
      { id: first.id, type: 'function', function: { name, arguments: '{"path":"a.md"}' } },
      { id: second.id, type: 'function', function: { name, arguments: '{"path":"b.md"}' }, extra_content },
    ],
  });
});

test('无索引的兼容端点可在同一帧发送多个完整函数', () => {
  const parser = createParser(tools);
  parser.accept(frame({ tool_calls: [
    { id: 'a', function: { name, arguments: { path: '1' } } },
    { id: 'b', function: { name, arguments: '{"path":"2"}' } },
  ] }, 'tool_calls'));
  expect(parser.finish()).toEqual([
    { id: 'a', name, arguments: { path: '1' } },
    { id: 'b', name, arguments: { path: '2' } },
  ]);
});

test('同索引的 ID 冲突、重复 ID、索引缺口和参数不完整均拒绝整批', () => {
  const valid = { ...first, function: { name, arguments: '{}' } };
  const other = { ...valid, index: 1, id: 'call-2' };
  for (const frames of [
    [[first], [{ ...last, index: 1 }]],
    [[first], [{ ...last, id: 'call-2' }]],
    [[valid, { ...other, id: valid.id }]],
    [[valid, { ...other, index: 0 }]],
    [[valid, { ...other, index: 2 }]],
    [[valid, { ...other, index: -1 }]],
    [[valid, { ...other, index: 0.5 }]],
    [[valid, { ...other, function: { name, arguments: '{' } }]],
    [[valid, { ...other, function: { name: 'shell_run', arguments: '{}' } }]],
    [[first, { ...first, index: 1, id: 'call-2' }], [{ function: last.function }]],
  ]) {
    const parser = createParser(tools);
    expect(() => {
      for (const items of frames) parser.accept(frame({ tool_calls: items }));
      parser.finish(true);
    }).toThrow();
  }
});
