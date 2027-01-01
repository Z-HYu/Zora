import { expect, test } from 'bun:test';
import { buildToolCalls, buildToolResult } from '../../src/models/adapters/tool-calling/protocols/anthropic/input';
import { createParser } from '../../src/models/adapters/tool-calling/protocols/anthropic/output';

const name = 'file_read';
const tools = [{ name, description: '读取文件', inputSchema: { type: 'object' } }];
const start = (index: number, content_block: object) => ({ type: 'content_block_start', index, content_block });
const delta = (index: number, delta: object) => ({ type: 'content_block_delta', index, delta });
const stop = (index: number) => ({ type: 'content_block_stop', index });
const call = { type: 'tool_use', id: 'tool-1', name, input: {} };

test('Anthropic 按顺序保留已签名和已隐藏的思考块，工具输入只来自本块', () => {
  const parser = createParser(tools);
  const redacted = { type: 'redacted_thinking', data: 'opaque' };
  for (const frame of [
    start(0, { type: 'thinking', thinking: '' }),
    delta(0, { type: 'thinking_delta', thinking: '读' }),
    delta(0, { type: 'thinking_delta', thinking: '取' }),
    delta(0, { type: 'signature_delta', signature: 'sig' }), stop(0),
    start(1, redacted), stop(1),
    start(2, { type: 'text', text: '正文' }), stop(2),
    start(3, call),
    delta(3, { type: 'input_json_delta', partial_json: '{"path":' }),
    delta(3, { type: 'input_json_delta', partial_json: '"a.md"}' }), stop(3),
    { type: 'message_delta', delta: { stop_reason: 'tool_use' } }, { type: 'message_stop' },
  ]) parser.accept(frame);
  const result = parser.finish();
  expect(result).toEqual([{
    id: call.id, name, arguments: { path: 'a.md' },
    thinkingBlocks: [{ type: 'thinking', thinking: '读取', signature: 'sig' }, redacted],
  }]);
  expect(buildToolCalls(result, '正文')).toEqual({
    role: 'assistant',
    content: [
      { type: 'thinking', thinking: '读取', signature: 'sig' }, redacted,
      { type: 'text', text: '正文' }, { ...call, input: { path: 'a.md' } },
    ],
  });
});

test('Anthropic 用用户消息回传工具结果，失败和拒绝附带错误标记', () => {
  const content = '读取结果';
  for (const status of ['completed', 'failed', 'denied'] as const) {
    expect(buildToolResult({ role: 'tool', toolCallId: call.id, name, status, content })).toEqual({
      role: 'user',
      content: [{
        type: 'tool_result', tool_use_id: call.id, content, ...(status === 'completed' ? {} : { is_error: true }),
      }],
    });
  }
});

test('工具输入的块索引必须匹配，输入块和消息均需结束', () => {
  const broken = createParser(tools);
  broken.accept(start(0, call));
  expect(() => broken.accept(delta(1, { type: 'input_json_delta', partial_json: '{}' }))).toThrow();
  const partial = createParser(tools);
  partial.accept(start(0, call));
  partial.accept(stop(0));
  expect(() => partial.finish()).toThrow();
  const duplicate = createParser(tools);
  duplicate.accept(start(0, call));
  duplicate.accept(stop(0));
  expect(() => duplicate.accept(start(0, call))).toThrow();
});

test('按内容块索引收集交错的 tool_use，回传全部输入且不重复思考块', () => {
  const parser = createParser(tools);
  const redacted = { type: 'redacted_thinking', data: 'opaque' };
  const second = { ...call, id: 'tool-2' };
  const fragment = (index: number, partial_json: string) => delta(index, { type: 'input_json_delta', partial_json });
  for (const chunk of [
    start(0, redacted), stop(0),
    start(1, call), fragment(1, '{"path":'),
    start(2, second), fragment(2, '{"path":"b.md"}'), stop(2),
    fragment(1, '"a.md"}'), stop(1),
    { type: 'message_delta', delta: { stop_reason: 'tool_use' } }, { type: 'message_stop' },
  ]) parser.accept(chunk);
  const calls = parser.finish();
  expect(calls).toEqual([
    { id: call.id, name, arguments: { path: 'a.md' }, thinkingBlocks: [redacted] },
    { id: second.id, name, arguments: { path: 'b.md' } },
  ]);
  expect(buildToolCalls(calls, '')).toEqual({
    role: 'assistant',
    content: [redacted, { ...call, input: { path: 'a.md' } }, { ...second, input: { path: 'b.md' } }],
  });
});

test('同批后续调用缺少结束块或重复厂商 ID 时不交付首个调用', () => {
  for (const tail of [[start(1, { ...call, id: 'other' })], [start(1, call), stop(1)]]) {
    const parser = createParser(tools);
    expect(() => {
      for (const chunk of [start(0, call), stop(0), ...tail, { type: 'message_stop' }]) parser.accept(chunk);
      parser.finish();
    }).toThrow();
  }
});
