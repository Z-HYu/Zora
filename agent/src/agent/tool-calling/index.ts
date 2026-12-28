import type { ModelCapability } from '../../models/capability';
import type { Tool } from '../../tools/types';
import type { ToolCallingContext } from './types';

export type { ToolCallingContext, ToolCallingProtocol } from './types';

/** 无可用工具时禁用工具调用，否则根据模型能力选择原生协议或提示词协议。 */
export function resolveToolCalling(
  capability: ModelCapability,
  tools: readonly Tool[],
): ToolCallingContext {
  if (!tools.length) {
    return { protocol: 'none', tools: [] };
  }

  return {
    protocol: capability.supportToolCalling
      ? 'native'
      : 'prompt',
    tools,
  };
}
