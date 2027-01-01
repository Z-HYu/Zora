import { expect, test } from 'bun:test';
import { buildToolCalls, buildToolResult } from '../../src/models/adapters/tool-calling/protocols/ollama/input';
import { createParser } from '../../src/models/adapters/tool-calling/protocols/ollama/output';

const name = 'file_read';
const tools = [{ name, description: '读取文件', inputSchema: { type: 'object' } }];
const call = { function: { name, arguments: { path: 'a.md' } } };

test('Ollama 兼容对象和序列化参数，确认 done 后才返回', () => {
  for (const args of [call.function.arguments, JSON.stringify(call.function.arguments)]) {
    const parser = createParser(tools);
    parser.accept({ message: { content: '正文', tool_calls: [{ function: { name, arguments: args } }] }, done: false });
    parser.accept({ done: true, done_reason: 'stop' });
    const result = parser.finish();
    expect(result).toEqual([{ name, arguments: call.function.arguments }]);
    expect(buildToolCalls(result, '正文')).toEqual({ role: 'assistant', content: '正文', tool_calls: [call] });
  }
});

test('Ollama 用工具名称关联结果，失败和拒绝在正文中保留状态', () => {
  const content = '读取结果';
  for (const status of ['completed', 'failed', 'denied'] as const) {
    expect(buildToolResult({ role: 'tool', toolCallId: 'local-id', name, status, content })).toEqual({
      role: 'tool',
      tool_name: name,
      content: status === 'completed' ? content : JSON.stringify({ status, error: content }),
    });
  }
});

test('Ollama 可跨帧返回同名调用，按声明顺序合成一条助手消息', () => {
  const parser = createParser(tools);
  const second = { function: { name, arguments: { path: 'b.md' } } };
  const third = { function: { name, arguments: { path: 'c.md' } } };
  parser.accept({ message: { tool_calls: [call, second] } });
  parser.accept({ message: { tool_calls: [third] }, done: true });
  const calls = parser.finish();
  expect(calls).toEqual([call, second, third].map((item) => item.function));
  expect(buildToolCalls(calls, '')).toEqual({ role: 'assistant', content: '', tool_calls: [call, second, third] });
});

test('Ollama 截断或厂商 ID 重复的调用不能进入执行层', () => {
  const partial = createParser(tools);
  partial.accept({ message: { tool_calls: [call] } });
  expect(() => partial.finish()).toThrow();
  const repeated = createParser(tools);
  const item = { id: 'same-id', ...call };
  repeated.accept({ message: { tool_calls: [item] } });
  repeated.accept({ message: { tool_calls: [item] }, done: true });
  expect(() => repeated.finish()).toThrow();
});
