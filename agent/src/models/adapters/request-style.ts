import type { ModelProvider } from '../capability';

/** 同一请求的工具定义、历史消息、推理参数和输出解析共用的传输协议。 */
export type RequestStyle =
  | 'openai_chat'
  | 'anthropic_messages'
  | 'gemini_native'
  | 'ollama_native';

/** 端点未指明协议时的厂商默认值。新增厂商时必须显式选择协议。 */
export const DEFAULT_REQUEST_STYLES: Readonly<Record<ModelProvider, RequestStyle>> = {
  mock: 'openai_chat',
  openai: 'openai_chat',
  openai_compatible: 'openai_chat',
  anthropic: 'anthropic_messages',
  gemini: 'gemini_native',
  ollama: 'ollama_native',
  custom: 'openai_chat',
  zhipu: 'openai_chat',
  deepseek: 'openai_chat',
  qwen: 'openai_chat',
  moonshot: 'openai_chat',
  minimax: 'openai_chat',
  siliconflow: 'openai_chat',
  volcengine: 'openai_chat',
  xai: 'openai_chat',
  together: 'openai_chat',
};

/** 优先识别明确的协议路径，再根据主机、端口和厂商设置选择实际请求格式。 */
export function resolveRequestStyle(
  endpoint: string,
  provider: ModelProvider = 'openai_compatible',
  name?: string,
): RequestStyle {
  const raw = endpoint.trim();
  const url = URL.parse(raw.includes('://') ? raw : `http://${raw}`);
  const path = (url?.pathname ?? raw).toLowerCase().replace(/\/+$/, '');
  const host = url?.hostname ?? '';

  // MiniMax、DeepSeek 等可在同一域名下同时提供多种兼容接口。
  if (path.endsWith('/messages') || /\/anthropic(?:\/v\d+)?$/.test(path)) return 'anthropic_messages';
  if (path.endsWith('/chat/completions') || /\/openai(?:\/v\d+)?$/.test(path)) return 'openai_chat';
  if (path.endsWith('/api/chat')) return 'ollama_native';
  if (/\/models\/[^/]+:(?:stream)?generatecontent$/.test(path)) return 'gemini_native';

  if (/(?:^|\.)anthropic\.com$/.test(host)) return 'anthropic_messages';
  if (host === 'generativelanguage.googleapis.com') return 'gemini_native';
  if (provider === 'ollama' || url?.port === '11434' || /\bollama\b/.test(host + path)) {
    return /\/v\d+$/.test(path) ? 'openai_chat' : 'ollama_native';
  }
  if (name?.toLowerCase().includes('anthropic')) return 'anthropic_messages';
  return DEFAULT_REQUEST_STYLES[provider];
}
