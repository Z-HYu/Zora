import { policyEngine } from '../../policies/engine';
import { effectiveRisk } from '../../skills/runtime';
import { toolRegistry } from '../../tools/registry';
import type { RunState, ToolCallRequest } from '../run/state';

const MAX_PARALLEL_CALLS = 4;

function canRunInParallel(state: RunState, call: ToolCallRequest): boolean {
  if (toolRegistry.getTool(call.toolName)?.executionMode !== 'parallel') return false;
  const risk = effectiveRisk(state, call);
  return risk === 'low' &&
    policyEngine.evaluate(call.toolName, risk, state.privacyMode, { remote: state.remote }) === 'approved';
}

/** 只取队首连续可并行的调用，遇到写入、审批或未声明并行能力的工具时停止分组。 */
export function nextToolGroup(state: RunState, pending: readonly ToolCallRequest[]): ToolCallRequest[] {
  const group: ToolCallRequest[] = [];
  for (const call of pending) {
    if (!canRunInParallel(state, call)) {
      if (!group.length) group.push(call);
      break;
    }
    group.push(call);
    if (group.length === MAX_PARALLEL_CALLS) break;
  }
  return group;
}
