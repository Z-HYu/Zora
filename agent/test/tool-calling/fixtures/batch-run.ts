import { spyOn } from 'bun:test';
import { AgentRunner } from '../../../src/agent/runner';
import { runStore } from '../../../src/agent/run/store';
import { EventBus } from '../../../src/events/bus';
import type { ZoraEvent } from '../../../src/events/protocol';
import { DEFAULT_CAPABILITY } from '../../../src/models/capability';
import { OpenAICompatibleBackend } from '../../../src/models/openai';
import { modelRouter } from '../../../src/models/router';
import type { ModelToolCall } from '../../../src/models/types';

export const read = (path: string) => ({ name: 'file_read', arguments: { path } });
export const shell = (command: string) => ({ name: 'shell_run', arguments: { command } });

function response(delta: object, finish = 'stop') {
  const frames = [{ delta }, { delta: {}, finish_reason: finish }];
  return new Response(frames.map((choice) => 'data: ' + JSON.stringify({ choices: [choice] }) + '\n\n')
    .join('') + 'data: [DONE]\n\n');
}

/** 使用实际请求编码、流解析和执行循环，模拟路由、一次批量回复和最终回答。 */
export function batchRun(calls: ModelToolCall[], options: {
  native?: boolean;
  maxToolCalls?: number;
  allowed?: string[];
} = {}) {
  const native = options.native ?? true;
  const backend = new OpenAICompatibleBackend('test', 'Test', 'https://demo.invalid/v1', '', 'demo', 'openai');
  const getBackend = spyOn(modelRouter, 'getBackend').mockReturnValue(backend);
  const getCapability = spyOn(modelRouter, 'getCapability').mockReturnValue({
    ...DEFAULT_CAPABILITY, provider: 'openai', supportToolCalling: native,
  });
  const tools = options.allowed ?? Array.from(new Set(calls.map((call) => call.name)));
  const route = { intent: 'execution', complexity: 'complex', tools };
  const toolCalls = calls.map((call, index) => ({
    index, id: 'vendor-' + index, type: 'function',
    function: { name: call.name, arguments: JSON.stringify(call.arguments) },
  }));
  const blocks = calls.map(({ name, arguments: input }) =>
    '<<<tool_call>>>' + JSON.stringify({ name, input }) + '<<<end>>>',
  ).join('\n');
  const fetch = spyOn(globalThis, 'fetch')
    .mockRejectedValue(new Error('出现额外模型请求'))
    .mockResolvedValueOnce(response({ content: JSON.stringify(route) }))
    .mockResolvedValueOnce(native
      ? response({ tool_calls: toolCalls }, 'tool_calls')
      : response({ content: blocks }))
    .mockResolvedValueOnce(response({ content: '完成' }));
  const events = new EventBus();
  const seen: ZoraEvent[] = [];
  events.subscribe((event) => { seen.push(event); });
  const runner = new AgentRunner({ events });
  const state = runner.createRun({
    modelId: backend.id, privacyMode: 'allow_cloud', input: [{ type: 'text', text: '执行这些操作' }],
    budgets: options.maxToolCalls === undefined ? {} : { maxToolCalls: options.maxToolCalls },
  });
  return {
    state, events, seen, runner,
    requests: () => fetch.mock.calls.map(([, init]) => JSON.parse(String(init?.body))),
    reload() {
      runStore.delete(state.id);
      const resumed = new AgentRunner({ events });
      resumed.recoverInterruptedRuns();
      return { state: runStore.require(state.id), runner: resumed };
    },
    dispose() {
      fetch.mockRestore();
      getCapability.mockRestore();
      getBackend.mockRestore();
      runner.deleteThread(state.threadId);
    },
  };
}
