import { expect, test } from 'bun:test';
import { collectModelResult } from '../../src/agent/inference/output-parser';
import { buildToolPrompt } from '../../src/agent/tool-calling/prompt/input';
import type { ModelStreamEvent } from '../../src/models/types';
import { args, tool } from './fixtures/provider-streams';

const { name } = tool;

test('提示词声明保留必填和可选参数，紧凑模式只省略描述', () => {
  const tools = [{
    ...tool, risk: 'low' as const, execute: async () => '',
    inputSchema: { ...tool.inputSchema, properties: { ...tool.inputSchema.properties, limit: { type: 'number' } } },
  }];
  const normal = buildToolPrompt(tools, false);
  expect(normal).toContain('<<<tool_call>>>');
  expect(normal).toContain('<<<end>>>');
  expect(normal).toContain('file_read(path, limit?): 读取指定文件');
  const compact = buildToolPrompt(tools, true);
  expect(compact).toContain('file_read(path, limit?)');
  expect(compact).not.toContain(tool.description);
});

test('提示词协议跳过代码围栏中的示例，保留 JSON 字符串里的结束标记', async () => {
  const input = { path: 'a"<<<end>>>b' };
  const marker = '<<<tool_call>>>' + JSON.stringify({ name, input }) + '<<<end>>>';
  const example = '~~~~md\n```\n' + marker + '\n```\n~~~~\n';
  async function* stream() {
    for (const text of example + marker) yield { text, done: false };
  }
  expect(await collectModelResult(stream(), { runId: 'r' }))
    .toMatchObject({ type: 'tool_call', text: example, toolCalls: [{ toolName: name, input }] });
});

test('原生模式保留正文中的协议示例，禁用模式拒绝调用，提示词模式兼容别名', async () => {
  const marker = '<<<tool_call>>>{"tool":"file_read","arguments":{"path":"示例"}}<<<end>>>';
  async function* stream() {
    for (const text of marker) yield { text, done: false };
  }
  const runId = 'r';
  expect(await collectModelResult(stream(), { runId, protocol: 'native' }))
    .toMatchObject({ type: 'final', text: marker });
  expect(await collectModelResult(stream(), { runId, protocol: 'prompt' }))
    .toMatchObject({ type: 'tool_call', toolCalls: [{ toolName: name, input: { path: '示例' } }] });
  await expect(collectModelResult(stream(), { runId, protocol: 'none' })).rejects.toThrow();
});

test('同轮多个完整结构化调用或提示词调用均不能覆盖先前的调用', async () => {
  async function* twice(event: ModelStreamEvent) {
    yield event;
    yield event;
  }
  const opts = { runId: 'r' };
  const result = await collectModelResult(twice({ done: false, toolCall: { name, arguments: args } }), opts);
  if (result.type !== 'tool_call') throw new Error('缺少调用');
  expect(result.toolCalls).toHaveLength(2);
  expect(result.toolCalls[0]!.id).not.toBe(result.toolCalls[1]!.id);
  const text = '<<<tool_call>>>{"name":"file_read","input":{}}<<<end>>>';
  expect(await collectModelResult(twice({ done: false, text }), opts)).toMatchObject({
    type: 'tool_call', text: '', toolCalls: [{ toolName: name }, { toolName: name }],
  });
});

test('多调用支持连续块和数组，分片和 JSON 内嵌标记不影响配对，损坏的后续块阻止部分执行', async () => {
  const block = (value: unknown) => '<<<tool_call>>>' + JSON.stringify(value) + '<<<end>>>';
  const entries = [{ name, input: { path: '<<<end>>>' } }, { name, input: args }];
  async function* stream(value: string) {
    for (const text of value) yield { text, done: false };
  }
  for (const suffix of [block(entries), entries.map(block).join('\n')]) {
    const deltas: string[] = [];
    const result = await collectModelResult(stream('读取文件' + suffix), {
      runId: 'r', protocol: 'prompt', onDelta: (_, delta) => { deltas.push(delta); },
    });
    expect(deltas.join('')).toBe('读取文件');
    expect(result).toMatchObject({ type: 'tool_call', toolCalls: entries.map(({ name, input }) => ({ toolName: name, input })) });
  }
  for (const suffix of ['<<<tool_call>>>{', block({ name, input: [] }), block({ name: 'bad name' })]) {
    await expect(collectModelResult(stream(block(entries[0]) + suffix), { runId: 'r' })).rejects.toThrow();
  }
});
