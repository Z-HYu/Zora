import type { Tool } from '../../../tools/types';

const PROTOCOL = `Use only the tools listed below. Emit one block per call. For independent actions, emit consecutive blocks in one reply:
<<<tool_call>>>
{"name":"tool_name","input":{...}}
<<<end>>>
Wait for results before requesting dependent actions. Otherwise reply in plain text. Do not repeat successful actions.`;

/** 生成工具调用指令及工具目录，紧凑模式下省略描述。 */
export function buildToolPrompt(tools: readonly Tool[], compact: boolean): string {
  const lines = tools.map((tool) => {
    const schema = tool.inputSchema;
    const required = new Set(Array.isArray(schema?.required) ? schema.required : []);
    const signature = Object.keys(schema?.properties ?? {})
      .map((key) => required.has(key) ? key : key + '?').join(', ');
    const description = compact ? '' : ': ' + tool.description.slice(0, 140);
    const constraints = tool.name === 'image_generate'
      ? ' Use only these options. Leave unspecified settings at their defaults. Report unsupported exact sizes and any result warnings. ' +
      JSON.stringify(schema.properties)
      : '';
    return `- ${tool.name}(${signature})${description}${constraints}`;
  });
  return [PROTOCOL, 'Available tools:', ...lines].join('\n');
}
