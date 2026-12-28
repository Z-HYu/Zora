import { isToolName } from '../../tools/tool-name';
import type { ModelToolDefinition } from '../types';
import type { RequestStyle } from './thinking';

/**
 * 按厂商协议写入原生工具定义，直接使用注册名。
 * 名称不合法或重名时，在修改请求体之前抛出异常。
 */
export function applyToolsToRequestBody(options: {
  body: Record<string, unknown>;
  style: RequestStyle;
  tools?: readonly ModelToolDefinition[];
}): void {
  const { body, style, tools } = options;
  if (!tools?.length) return;

  const names = new Set<string>();
  const declarations = tools.map(({ name, description, inputSchema }) => {
    if (!isToolName(name) || names.has(name)) {
      throw new Error(`Invalid or duplicate tool name: ${name}`);
    }
    names.add(name);
    return { name, description, parameters: inputSchema };
  });

  switch (style) {
    case 'openai_chat':
    case 'ollama_native':
      body['tools'] = declarations.map((fn) => ({ type: 'function', function: fn }));
      break;
    case 'anthropic_messages':
      body['tools'] = declarations.map(({ name, description, parameters }) => ({
        name, description, input_schema: parameters,
      }));
      break;
    case 'gemini_native':
      body['tools'] = [{
        functionDeclarations: declarations.map(({ name, description, parameters }) => ({
          name, description, parametersJsonSchema: parameters,
        })),
      }];
      break;
  }
}
