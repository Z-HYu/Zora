import { expect, test } from 'bun:test';
import { buildToolCalls, buildToolResult } from '../../src/models/adapters/tool-calling/protocols/gemini/input';
import { createParser } from '../../src/models/adapters/tool-calling/protocols/gemini/output';

const name = 'file_read';
const tools = [{ name, description: '读取文件', inputSchema: { type: 'object' } }];
const call = { name, args: { path: 'a.md' }, id: 'call-1' };
const frame = (parts: object[], finishReason?: string) => ({ candidates: [{ content: { parts }, finishReason }] });

test('Gemini 仅保留实际工具调用所在片段的签名', () => {
  const parser = createParser(tools);
  parser.accept(frame([{ text: '正文', thoughtSignature: 'unrelated' }]));
  parser.accept(frame([{ thought: true, functionCall: call }, { functionCall: call, thoughtSignature: 'sig' }]));
  parser.accept({ candidates: [{ finishReason: 'STOP' }] });
  const result = parser.finish();
  expect(result).toEqual([{ name, arguments: call.args, id: call.id, thoughtSignature: 'sig' }]);
  expect(buildToolCalls(result, '正文')).toEqual({
    role: 'model', parts: [{ text: '正文' }, { functionCall: call, thoughtSignature: 'sig' }],
  });
});

test('Gemini 按调用标识和名称匹配结果，失败和拒绝保留各自状态', () => {
  const content = '读取结果';
  for (const status of ['completed', 'failed', 'denied'] as const) {
    const response = status === 'completed' ? { output: content } : { error: content, status };
    expect(buildToolResult({ role: 'tool', toolCallId: call.id, name, status, content })).toEqual({
      role: 'user', parts: [{ functionResponse: { id: call.id, name, response } }],
    });
  }
});

test('Gemini 合并多帧多 Part 函数调用，签名只随对应的函数回传', () => {
  const parser = createParser(tools);
  const second = { name, args: { path: 'b.md' }, id: 'call-2' };
  const third = { name, args: { path: 'c.md' } };
  parser.accept(frame([{ functionCall: call, thoughtSignature: 'sig' }, { functionCall: second }]));
  parser.accept(frame([{ functionCall: third }], 'STOP'));
  const calls = parser.finish();
  expect(calls).toEqual([
    { name, arguments: call.args, id: call.id, thoughtSignature: 'sig' },
    { name, arguments: second.args, id: second.id },
    { name, arguments: third.args },
  ]);
  expect(buildToolCalls(calls, '')).toEqual({
    role: 'model',
    parts: [{ functionCall: call, thoughtSignature: 'sig' }, { functionCall: second }, { functionCall: third }],
  });
});

test('Gemini 不执行不完整、ID 重复或未授权的调用', () => {
  for (const parts of [
    [{ functionCall: call }, { functionCall: call }],
    [{ functionCall: { name, willContinue: true } }],
    [{ functionCall: { name, partialArgs: [] } }],
    [{ functionCall: { ...call, name: 'file_write' } }],
  ]) {
    const parser = createParser(tools);
    expect(() => {
      parser.accept(frame(parts, 'STOP'));
      parser.finish();
    }).toThrow();
  }
});
