import { t } from '../../../../i18n/locale';
import { isToolName } from '../../../../tools/tool-name';
import type { ModelToolCall, ModelToolDefinition } from '../../../types';
import { parseArguments } from './arguments';

/** 写入厂商请求体前校验所有注册名，禁止重名和非法名称。 */
export function validateToolDefinitions(tools: readonly ModelToolDefinition[]): void {
  const names = new Set<string>();
  for (const { name } of tools) {
    if (typeof name !== 'string' || !isToolName(name) || names.has(name)) {
      throw new Error(`Invalid or duplicate tool name: ${name}`);
    }
    names.add(name);
  }
}

/** 中止解析不完整或不满足协议要求的调用。 */
export function invalidCall(): never {
  throw new Error(t('model.invalidToolCall'));
}

/** 读取单个工具调用的名称、标识和参数。原始参数留到流结束后统一校验。 */
export function readCall(id: unknown, name: unknown, args: unknown): ModelToolCall {
  if (typeof name !== 'string' || (id != null && typeof id !== 'string')) invalidCall();
  return { ...(id ? { id } : {}), name, arguments: args === undefined ? {} : args };
}

/** 整批校验工具权限、厂商 ID 唯一性和参数。任一调用无效时，不交付同批的其他调用。 */
export function finishCalls(
  tools: readonly ModelToolDefinition[],
  calls: readonly ModelToolCall[],
  complete: boolean,
): ModelToolCall[] {
  if (!calls.length) return [];
  if (!complete) invalidCall();
  const allowed = new Set(tools.map((tool) => tool.name));
  const ids = new Set<string>();
  return calls.map((call) => {
    if (!isToolName(call.name)) invalidCall();
    if (!allowed.has(call.name)) throw new Error(t('agent.denied'));
    if (call.id !== undefined) {
      if (!call.id.trim() || ids.has(call.id)) invalidCall();
      ids.add(call.id);
    }
    return { ...call, arguments: parseArguments(call.arguments) };
  });
}
