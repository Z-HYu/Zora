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
import { applyToolsToRequestBody } from './adapters/tool-callings';
import {
  applyThinkingToRequestBody,
  extractReasoningFromChunk,
  extractTextFromChunk,
  type RequestStyle,
} from './adapters/thinking';

function extractSystemText(content: string | ContentPart[]): string {
  if (typeof content === 'string') return content.trim();
  return content
    .map((p) => (p.type === 'text' ? p.text : ''))
    .filter(Boolean)
    .join('\n')
    .trim();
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
  a: string | AnthropicBlock[],
  b: string | AnthropicBlock[],
): string | AnthropicBlock[] {
  if (typeof a === 'string' && typeof b === 'string') {
    return `${a}\n\n${b}`;
  }
  const toBlocks = (c: string | AnthropicBlock[]): AnthropicBlock[] =>
    typeof c === 'string' ? [{ type: 'text', text: c }] : c;
  return [...toBlocks(a), ...toBlocks(b)];
}

/**
 * Builds an Anthropic `/messages` payload that preserves ALL system segments
 * (e.g. static prompt + rolling compaction summary) and merges consecutive
 * same-role turns so multi-part user context never triggers role alternation errors.
 */
const DATA_URL_RE = /^data:([^;]+);base64,(.+)$/;
const ANTHROPIC_PATH_RE = /\/anthropic(?:\/v\d+)?(?:\/messages)?$/i;
const OLLAMA_OPENAI_COMPAT_RE = /\/v\d+(?:\/chat\/completions)?$/i;
const VISION_UNSUPPORTED_RE =
  /image_url|unknown variant|multimodal|vision|does not support image|image input|not supported.*image|invalid.*image/i;

function trimTrailingSlashes(url: string): string {
  return url.trim().replace(/\/+$/, '');
}

export function resolveRequestStyle(
  endpoint: string,
  provider?: ModelProvider,
  name?: string,
): RequestStyle {
  const base = trimTrailingSlashes(endpoint);
  const lower = base.toLowerCase();
  const lowerName = (name ?? '').toLowerCase();

  if (
    provider === 'anthropic' ||
    lower.includes('anthropic.com') ||
    ANTHROPIC_PATH_RE.test(base) ||
    lower.endsWith('/messages') ||
    lowerName.includes('anthropic')
  ) {
    return 'anthropic_messages';
  }

  const isGeminiEndpoint =
    provider === 'gemini' ||
    lower.includes('generativelanguage.googleapis.com');
  if (isGeminiEndpoint && !lower.includes('/openai')) {
    return 'gemini_native';
  }

  const isOllamaEndpoint =
    provider === 'ollama' || /:11434\b|ollama/i.test(base);
  if (isOllamaEndpoint && !OLLAMA_OPENAI_COMPAT_RE.test(base)) {
    return 'ollama_native';
  }

  return 'openai_chat';
}

export function buildOpenAIChatUrl(endpoint: string): string {
  const base = trimTrailingSlashes(endpoint);
  if (base.toLowerCase().endsWith('/chat/completions')) return base;
  return `${base}/chat/completions`;
}

export function buildAnthropicMessagesUrl(endpoint: string): string {
  const base = trimTrailingSlashes(endpoint);
  if (base.toLowerCase().endsWith('/messages')) return base;
  if (/\/v\d+$/i.test(base)) return `${base}/messages`;
  return `${base}/v1/messages`;
}

export function buildGeminiNativeStreamUrl(
  endpoint: string,
  modelId: string,
): string {
  const base = trimTrailingSlashes(endpoint).replace(
    /:(?:streamGenerateContent|generateContent)$/i,
    '',
  );
  if (/\/models\/[^/]+$/i.test(base)) {
    return `${base}:streamGenerateContent?alt=sse`;
  }
  const encodedModel = encodeURIComponent(modelId);
  if (/\/v\d+(?:beta|alpha)?$/i.test(base)) {
    return `${base}/models/${encodedModel}:streamGenerateContent?alt=sse`;
  }
  return `${base}/v1beta/models/${encodedModel}:streamGenerateContent?alt=sse`;
}

export function buildOllamaNativeChatUrl(endpoint: string): string {
  const base = trimTrailingSlashes(endpoint);
  if (/\/api\/chat$/i.test(base)) return base;
  if (/\/api$/i.test(base)) return `${base}/chat`;
  return `${base}/api/chat`;
}

export function buildAnthropicPayload(
  modelId: string,
  request: ModelRequest,
): Record<string, unknown> {
  const systemParts = request.messages
    .filter((m) => m.role === 'system')
    .map((m) => extractSystemText(m.content))
    .filter(Boolean);

  const mergedMessages: Array<{
    role: 'user' | 'assistant';
    content: string | AnthropicBlock[];
  }> = [];

  for (const m of request.messages) {
    if (m.role === 'system') continue;
    const role: 'user' | 'assistant' =
      m.role === 'assistant' ? 'assistant' : 'user';
    const converted = toAnthropicContent(m.content);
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
    .map((m) => extractSystemText(m.content))
    .filter(Boolean)
    .join('\n\n');

  const contents: Array<{ role: 'user' | 'model'; parts: GeminiPart[] }> = [];
  for (const m of request.messages) {
    if (m.role === 'system') continue;
    const role: 'user' | 'model' = m.role === 'assistant' ? 'model' : 'user';
    const parts = toGeminiParts(m.content);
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
  const messages = request.messages.map((m) => {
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

  async* generateStream(
    request: ModelRequest,
  ): AsyncGenerator<ModelStreamEvent, void, unknown> {
    try {
      const baseUrl = trimTrailingSlashes(this.endpoint);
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

      let url = buildOpenAIChatUrl(baseUrl);
      let headers: Record<string, string> = {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${this.apiKey}`,
      };
      let body: Record<string, unknown> = {
        model: this.modelId,
        messages: request.messages,
        stream: true,
        temperature: request.temperature ?? 0.7,
      };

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
      }

      if (request.tools?.length && policy?.allowTools !== false) {
        applyToolsToRequestBody({ body, style, tools: request.tools });
      }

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

      const reader = response.body?.getReader();
      if (!reader) {
        throw new Error(t('model.noBody'));
      }

      const decoder = new TextDecoder();
      let buffer = '';

      while (true) {
        const { value, done } = await reader.read();
        if (done) break;

        buffer += decoder.decode(value, { stream: true });
        const lines = buffer.split('\n');
        buffer = lines.pop() || '';

        for (const line of lines) {
          const cleaned = line.trim();
          if (!cleaned) continue;

          if (style === 'ollama_native') {
            try {
              const data = JSON.parse(cleaned) as Record<string, unknown>;
              const reasoningText = extractReasoningFromChunk(data, style);
              const chunkText = extractTextFromChunk(data, style);
              if (reasoningText) {
                yield { reasoning: reasoningText, done: false };
              }
              if (chunkText) {
                yield { text: chunkText, done: false };
              }
            } catch {
              // incomplete JSON line
            }
            continue;
          }

          if (cleaned === 'data: [DONE]') continue;

          if (cleaned.startsWith('data: ')) {
            try {
              const data = JSON.parse(cleaned.slice(6)) as Record<string, unknown>;
              const reasoningText = extractReasoningFromChunk(data, style);
              const chunkText = extractTextFromChunk(data, style);
              if (reasoningText) {
                yield { reasoning: reasoningText, done: false };
              }
              if (chunkText) {
                yield { text: chunkText, done: false };
              }
            } catch {
              // incomplete JSON buffer
            }
          }
        }
      }
      yield { done: true };
    } catch (err: any) {
      yield { done: true, error: err?.message || t('error.unknown') };
    }
  }
}
