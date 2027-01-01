import type { ModelToolDefinition } from '../../types';
import type { RequestStyle } from '../request-style';
import { toolCallingAdapters } from './registry';
import { validateToolDefinitions } from './utils/validation';

export { toolCallingAdapters };
export type { ToolCallParser, ToolCallingAdapter } from './types';

/** 先完整校验本轮工具，再按当前端点的传输协议写入请求体。 */
export function applyToolsToRequestBody(options: {
  /** 通过校验后原地写入工具声明的请求体。 */
  body: Record<string, unknown>;
  /** 根据当前端点选定的传输协议。 */
  style: RequestStyle;
  /** 本次可用的工具，空数组或缺省时不修改请求体。 */
  tools?: readonly ModelToolDefinition[];
}): void {
  const { body, style, tools } = options;
  if (!tools?.length) return;
  validateToolDefinitions(tools);
  body['tools'] = toolCallingAdapters[style].buildTools(tools);
}
