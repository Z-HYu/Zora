import { t } from '../../../i18n/locale';
import type { ModelToolCall } from '../../../models/types';
import { isToolName } from '../../../tools/tool-name';

export const TOOL_OPEN = '<<<tool_call>>>';
// 跳过 JSON 字符串及转义字符，允许工具参数本身包含协议标记。
const STRING_OR_END = /"(?:\\.|[^"\\])*"|<<<end>>>/gi;

function inCodeExample(prefix: string): boolean {
  let fence = '';
  for (const match of prefix.matchAll(/^[ \t]*(`{3,}|~{3,})(.*)$/gm)) {
    const marker = match[1]!;
    if (!fence) fence = marker;
    else if (marker.startsWith(fence) && !match[2]!.trim()) fence = '';
  }
  if (fence) return true;
  const line = prefix.slice(prefix.lastIndexOf('\n') + 1);
  let inline = '';
  for (const marker of line.match(/`+/g) ?? []) {
    if (!inline) inline = marker;
    else if (inline === marker) inline = '';
  }
  return Boolean(inline);
}

/** 只暂存可能跨分块的标记及调用正文，返回可以立即展示的文本终点。 */
export function visibleTextEnd(text: string, from: number): number {
  for (let i = text.indexOf('<', from); i >= 0; i = text.indexOf('<', i + 1)) {
    const token = text.slice(i, i + TOOL_OPEN.length).toLowerCase();
    if (!TOOL_OPEN.startsWith(token)) continue;
    if (token.length < TOOL_OPEN.length) return i;
    if (!inCodeExample(text.slice(0, i))) return i;
  }
  return text.length;
}

function readCall(value: unknown): ModelToolCall {
  if (!value || typeof value !== 'object' || Array.isArray(value)) throw new Error(t('model.invalidToolCall'));
  const item = value as Record<string, unknown>;
  const name = item['name'] ?? item['tool'];
  const input = item['input'] ?? item['arguments'] ?? {};
  if (typeof name !== 'string' || !isToolName(name) || typeof input !== 'object' || Array.isArray(input)) {
    throw new Error(t('model.invalidToolCall'));
  }
  return { name, arguments: input };
}

/** 支持连续调用块和块内数组。只在所有块都解析成功后交付，避免执行残缺批次的前半段。 */
export function parsePromptToolCalls(text: string): ModelToolCall[] {
  const calls: ModelToolCall[] = [];
  let offset = 0;
  const tokens = new RegExp(STRING_OR_END);
  while (offset < text.length) {
    if (text.slice(offset, offset + TOOL_OPEN.length).toLowerCase() !== TOOL_OPEN) {
      if (calls.length) throw new Error(t('model.invalidToolCall'));
      return [];
    }
    const start = offset + TOOL_OPEN.length;
    tokens.lastIndex = start;
    let end: RegExpExecArray | null;
    do {
      end = tokens.exec(text);
    } while (end && !end[0].startsWith('<'));
    if (!end) {
      if (calls.length) throw new Error(t('model.invalidToolCall'));
      return [];
    }
    let parsed: unknown;
    try {
      parsed = JSON.parse(text.slice(start, end.index));
    } catch {
      // 保留旧版单个无效示例原文，多调用中任何一个损坏都不能派发。
      if (calls.length || text.toLowerCase().includes(TOOL_OPEN, start)) throw new Error(t('model.invalidToolCall'));
      return [];
    }
    const entries = Array.isArray(parsed) ? parsed : [parsed];
    if (!entries.length) throw new Error(t('model.invalidToolCall'));
    for (const entry of entries) calls.push(readCall(entry));
    offset = tokens.lastIndex;
    while (offset < text.length && /\s/.test(text[offset]!)) offset++;
  }
  return calls;
}
