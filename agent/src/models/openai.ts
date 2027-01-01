import { createHash } from 'node:crypto';
import { fetchModel } from './transport';
import { t } from '../i18n/locale';
import type {
  ContentPart,
  ModelBackend,
  ModelRequest,
  ModelStreamEvent,
} from './types';
import type { ModelProvider } from './capability';
import { requestControls } from './parameterTrace';
import { applyToolsToRequestBody, toolCallingAdapters } from './adapters/tool-calling';
import { resolveRequestStyle } from './adapters/request-style';
import {
  buildAnthropicMessagesUrl, buildGeminiNativeStreamUrl, buildOllamaNativeChatUrl, buildOpenAIChatUrl, normalizeEndpoint,
} from './utils/request-url';
import { streamPayloads } from './utils/stream-payloads';
import {
  applyThinkingToRequestBody,
  extractReasoningFromChunk,
  extractTextFromChunk,
  inferProviderFromEndpoint,
} from './adapters/thinking';

export { resolveRequestStyle, buildAnthropicMessagesUrl, buildGeminiNativeStreamUrl, buildOllamaNativeChatUrl, buildOpenAIChatUrl };

function extractText(content: string | ContentPart[]): string {
  if (typeof content === 'string') return content;
  return content
    .map((p) => (p.type === 'text' ? p.text : ''))
    .filter(Boolean)
    .join('\n');
}

type AnthropicBlock =
  | { type: 'text'; text: string }
  | {
    type: 'image';
    source:
      | { type: 'base64'; media_type: string; data: string }
      | { type: 'url'; url: string };
  };

function toAnthropicContent(content: string | ContentPart[]): string | AnthropicBlock[] {
  if (typeof content === 'string') return content;
  const blocks: AnthropicBlock[] = [];
  for (const part of content) {
    if (part.type === 'text') {
      blocks.push({ type: 'text', text: part.text });
    } else if (part.type === 'image_url') {
      const url = part.image_url.url;
      const match = /^data:([^;]+);base64,(.+)$/.exec(url);
      if (match && match[1] && match[2]) {
        blocks.push({
          type: 'image',
          source: { type: 'base64', media_type: match[1], data: match[2] },
        });
      } else {
        blocks.push({
          type: 'image',
          source: { type: 'url', url },
        });
      }
    }
  }
  return blocks;
}

function mergeAnthropicContent(
  a: string | Record<string, unknown>[],
  b: string | Record<string, unknown>[],
): string | Record<string, unknown>[] {
  if (typeof a === 'string' && typeof b === 'string') {
    return `${a}\n\n${b}`;
  }
  const toBlocks = (c: string | Record<string, unknown>[]) =>
    typeof c === 'string' ? [{ type: 'text', text: c }] : c;
  return [...toBlocks(a), ...toBlocks(b)];
}

const DATA_URL_RE = /^data:([^;]+);base64,(.+)$/;
const VISION_UNSUPPORTED_RE =
  /image_url|unknown variant|multimodal|vision|does not support image|image input|not supported.*image|invalid.*image/i;

/** 按 Chat Completions 协议编码消息，避免把本地运行标识传给端点。 */
function buildOpenAIChatPayload(modelId: string, request: ModelRequest) {
  const adapter = toolCallingAdapters.openai_chat;
  return {
    model: modelId,
    messages: request.messages.map((message) => {
      if (message.role === 'tool') return adapter.buildToolResult(message);
      if (message.toolCalls?.length) return adapter.buildToolCalls(message.toolCalls, extractText(message.content));
      return { role: message.role, content: message.content };
    }),
    stream: true,
    temperature: request.temperature ?? 0.7,
  };
}

/** 合并相邻同角色消息，保留工具结果在用户内容块中的顺序。 */
export function buildAnthropicPayload(
  modelId: string,
  request: ModelRequest,
): Record<string, unknown> {
  const systemParts = request.messages
    .filter((m) => m.role === 'system')
    .map((m) => extractText(m.content).trim())
    .filter(Boolean);

  const adapter = toolCallingAdapters.anthropic_messages;
  const mergedMessages: Array<{
    role: 'user' | 'assistant';
    content: string | Record<string, unknown>[];
  }> = [];

  for (const m of request.messages) {
    if (m.role === 'system') continue;
    const encoded = m.role === 'tool'
      ? adapter.buildToolResult(m)
      : m.toolCalls?.length
        ? adapter.buildToolCalls(m.toolCalls, extractText(m.content))
        : { role: m.role, content: toAnthropicContent(m.content) };
    const { role, content: converted } = encoded;
    const last = mergedMessages[mergedMessages.length - 1];
    if (last && last.role === role) {
      last.content = mergeAnthropicContent(last.content, converted);
    } else {
      mergedMessages.push({ role, content: converted });
    }
  }

  return {
    model: modelId,
    messages: mergedMessages,
    system: systemParts.length > 0 ? systemParts.join('\n\n') : undefined,
    max_tokens: 4096,
    stream: true,
    temperature: request.temperature ?? 0.7,
  };
}

type GeminiPart =
  | { text: string }
  | { inlineData: { mimeType: string; data: string } }
  | { fileData: { mimeType: string; fileUri: string } };

function toGeminiParts(content: string | ContentPart[]): GeminiPart[] {
  if (typeof content === 'string') {
    return content ? [{ text: content }] : [];
  }
  const parts: GeminiPart[] = [];
  for (const part of content) {
    if (part.type === 'text') {
      if (part.text) parts.push({ text: part.text });
    } else if (part.type === 'image_url') {
      const url = part.image_url.url;
      const match = DATA_URL_RE.exec(url);
      if (match && match[1] && match[2]) {
        parts.push({
          inlineData: { mimeType: match[1], data: match[2] },
        });
      } else {
        parts.push({
          fileData: { mimeType: 'image/jpeg', fileUri: url },
        });
      }
    }
  }
  return parts;
}

export function buildGeminiNativePayload(
  request: ModelRequest,
): Record<string, unknown> {
  const systemText = request.messages
    .filter((m) => m.role === 'system')
    .map((m) => extractText(m.content).trim())
    .filter(Boolean)
    .join('\n\n');

  const adapter = toolCallingAdapters.gemini_native;
  const contents: Array<{ role: 'user' | 'model'; parts: Record<string, unknown>[] }> = [];
  for (const m of request.messages) {
    if (m.role === 'system') continue;
    const role: 'user' | 'model' = m.role === 'assistant' ? 'model' : 'user';
    const parts = m.role === 'tool'
      ? adapter.buildToolResult(m).parts
      : m.toolCalls?.length
        ? adapter.buildToolCalls(m.toolCalls, extractText(m.content)).parts
        : toGeminiParts(m.content);
    if (parts.length === 0) continue;
    const last = contents[contents.length - 1];
    if (last && last.role === role) {
      last.parts.push(...parts);
    } else {
      contents.push({ role, parts });
    }
  }

  return {
    ...(systemText ? { systemInstruction: { parts: [{ text: systemText }] } } : {}),
    contents,
    generationConfig: {
      temperature: request.temperature ?? 0.7,
    },
  };
}

export function buildOllamaNativePayload(
  modelId: string,
  request: ModelRequest,
): Record<string, unknown> {
  const adapter = toolCallingAdapters.ollama_native;
  const messages = request.messages.map((m) => {
    if (m.role === 'tool') return adapter.buildToolResult(m);
    if (m.toolCalls?.length) return adapter.buildToolCalls(m.toolCalls, extractText(m.content));
    if (typeof m.content === 'string') {
      return { role: m.role, content: m.content };
    }
    const texts: string[] = [];
    const images: string[] = [];
    for (const part of m.content) {
      if (part.type === 'text') {
        if (part.text) texts.push(part.text);
      } else if (part.type === 'image_url') {
        const raw = part.image_url.url.replace(/^data:[^;]+;base64,/, '');
        if (raw) images.push(raw);
      }
    }
    return {
      role: m.role,
      content: texts.join('\n'),
      ...(images.length > 0 ? { images } : {}),
    };
  });

  return {
    model: modelId,
    messages,
    stream: true,
    options: {
      temperature: request.temperature ?? 0.7,
    },
  };
}

export class OpenAICompatibleBackend implements ModelBackend {
  type = 'openai-compatible' as const;

  constructor(
    public id: string,
    public name: string,
    public endpoint: string,
    public apiKey: string,
    public modelId: string,
    /** Optional provider for vendor thinking params (overrides policy when set). */
    public provider?: ModelProvider,
  ) {}

  /** 配置 ID 可复用，按实际地址、模型与协议区分历史，避免将端点原文存入工具记录。 */
  get toolHistoryKey(): string {
    const endpoint = normalizeEndpoint(this.endpoint);
    const style = resolveRequestStyle(endpoint, this.provider, this.name);
    return createHash('sha256').update(JSON.stringify([endpoint, this.modelId, this.provider, style])).digest('hex');
  }

  async* generateStream(
    request: ModelRequest,
  ): AsyncGenerator<ModelStreamEvent, void, unknown> {
    try {
      const baseUrl = normalizeEndpoint(this.endpoint);
      const policy = request.policy;
      const style = resolveRequestStyle(baseUrl, this.provider ?? policy?.capability.provider, this.name);
      const provider: ModelProvider =
        this.provider ||
        policy?.capability.provider ||
        (style === 'anthropic_messages'
          ? 'anthropic'
          : style === 'gemini_native'
            ? 'gemini'
            : style === 'ollama_native'
              ? 'ollama'
              : 'openai_compatible');

      let url: string;
      let headers: Record<string, string>;
      let body: Record<string, unknown>;

      if (style === 'anthropic_messages') {
        url = buildAnthropicMessagesUrl(baseUrl);
        headers = {
          'Content-Type': 'application/json',
          'x-api-key': this.apiKey,
          'anthropic-version': '2023-06-01',
        };
        body = buildAnthropicPayload(this.modelId, request);
      } else if (style === 'gemini_native') {
        url = buildGeminiNativeStreamUrl(baseUrl, this.modelId);
        headers = {
          'Content-Type': 'application/json',
          'x-goog-api-key': this.apiKey,
        };
        body = buildGeminiNativePayload(request);
      } else if (style === 'ollama_native') {
        url = buildOllamaNativeChatUrl(baseUrl);
        headers = { 'Content-Type': 'application/json' };
        const trimmedKey = this.apiKey.trim();
        if (
          trimmedKey &&
          trimmedKey.toLowerCase() !== 'ollama' &&
          trimmedKey.toLowerCase() !== 'none'
        ) {
          headers['Authorization'] = `Bearer ${trimmedKey}`;
        }
        body = buildOllamaNativePayload(this.modelId, request);
      } else {
        url = buildOpenAIChatUrl(baseUrl);
        headers = {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${this.apiKey}`,
        };
        body = buildOpenAIChatPayload(this.modelId, request);
      }

      const tools = policy?.allowTools === false ? undefined : request.tools;
      applyToolsToRequestBody({ body, style, tools });

      if (policy) {
        applyThinkingToRequestBody({
          body,
          style,
          provider,
          thinking: policy.thinking,
          capability: policy.capability,
          modelId: this.modelId,
          endpoint: this.endpoint,
        });
      }

      request.onParameters?.(requestControls(body));
      const hasImageInput = request.messages.some(
        (m) => Array.isArray(m.content) && m.content.some((p) => p.type === 'image_url'),
      );

      const controller = new AbortController();
      const timeoutMs = 90_000;
      const timer = setTimeout(() => controller.abort(), timeoutMs);

      let response: Response;
      try {
        response = await fetchModel(url, {
          method: 'POST',
          headers,
          body: JSON.stringify(body),
          signal: request.signal ? AbortSignal.any([controller.signal, request.signal]) : controller.signal,
        });
      } catch (error) {
        if (controller.signal.aborted) {
          throw new Error(t('model.streamTimeout', timeoutMs / 1000), { cause: error });
        }
        throw error;
      } finally {
        clearTimeout(timer);
      }

      if (!response.ok) {
        const errorText = await response.text();
        if (
          hasImageInput &&
          (response.status === 400 || response.status === 422) &&
          VISION_UNSUPPORTED_RE.test(errorText)
        ) {
          throw new Error(
            t('model.vision', this.modelId, response.status, errorText.slice(0, 240)),
          );
        }
        throw new Error(t('model.http', response.status, errorText));
      }

      const calls = toolCallingAdapters[style].createParser(tools ?? [], inferProviderFromEndpoint(baseUrl, provider));
      let receivedDone = false;
      for await (const data of streamPayloads(response, style)) {
        if (data === '[DONE]') {
          receivedDone = true;
          break;
        }
        calls.accept(data);
        const reasoning = extractReasoningFromChunk(data, style);
        const text = extractTextFromChunk(data, style);
        if (reasoning) yield { reasoning, done: false };
        if (text) yield { text, done: false };
      }
      const toolCalls = calls.finish(receivedDone);
      if (toolCalls.length) yield { toolCalls, done: false };
      yield { done: true };
    } catch (err: any) {
      yield { done: true, error: err?.message || t('error.unknown') };
    }
  }
}
