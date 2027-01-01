/**
 * Vendor-specific thinking / reasoning request fields.
 * See docs/agent-task-routing.md R4.
 *
 * Important: never inject unknown fields into strict APIs (e.g. Gemini rejects
 * `enable_thinking` with HTTP 400).
 */

import type { ModelCapability, ModelProvider } from '../capability';
import type { ThinkingMode } from '../policy';
import type { RequestStyle } from './request-style';

export type { RequestStyle } from './request-style';

/** Infer provider from endpoint when metadata is wrong/missing. */
export function inferProviderFromEndpoint(
  endpoint: string,
  fallback: ModelProvider,
): ModelProvider {
  const u = endpoint.toLowerCase();
  if (u.includes('anthropic.com')) return 'anthropic';
  if (u.includes('googleapis.com') || u.includes('generativelanguage')) {
    return 'gemini';
  }
  if (u.includes('deepseek.com')) return 'deepseek';
  if (u.includes('bigmodel.cn') || u.includes('zhipuai')) return 'zhipu';
  if (u.includes('dashscope') || u.includes('aliyuncs.com')) return 'qwen';
  if (u.includes('moonshot.cn')) return 'moonshot';
  if (u.includes('minimax')) return 'minimax';
  if (u.includes('openai.com')) return 'openai';
  if (u.includes('11434') || u.includes('ollama')) return 'ollama';
  return fallback;
}

/**
 * Mutates `body` in place to enable/disable thinking per provider.
 * Best-effort: unknown / strict gateways no-op (prompt suppress still applies).
 */
export function applyThinkingToRequestBody(options: {
  body: Record<string, unknown>;
  style: RequestStyle;
  provider: ModelProvider;
  thinking: ThinkingMode;
  capability: ModelCapability;
  modelId?: string;
  endpoint?: string;
}): void {
  const { body, style, thinking, capability } = options;
  let provider = options.provider || capability.provider;
  if (options.endpoint) {
    provider = inferProviderFromEndpoint(options.endpoint, provider);
  }

  const wantOn = thinking === 'on';
  const wantOff = thinking === 'off';

  if (style === 'anthropic_messages') {
    if (wantOn && capability.supportsThinking) {
      // 思考和工具调用共用输出上限，预留至少一半给正文和工具参数。
      const limit = typeof body['max_tokens'] === 'number' ? body['max_tokens'] : 4096;
      if (limit >= 2048) {
        body['thinking'] = { type: 'enabled', budget_tokens: Math.min(8000, Math.floor(limit / 2)) };
        delete body['temperature'];
      }
    }
    if (wantOff && 'thinking' in body) {
      delete body['thinking'];
    }
    return;
  }

  // Gemini OpenAI-compat / native is strict protobuf JSON — no extra thinking keys.
  if (style === 'gemini_native' || provider === 'gemini') {
    return;
  }

  if (style === 'ollama_native') {
    body['think'] = wantOn;
    return;
  }

  switch (provider) {
    case 'openai': {
      // 模型设置中预填的 GPT-4o 不接受推理强度参数。
      if (/^gpt-4o(?:-|$)/i.test(options.modelId ?? '')) break;
      if (wantOff && capability.supportsDisableThinking) {
        const v = capability.thinkingOffValue || 'none';
        body['reasoning_effort'] = v;
      } else if (wantOn) {
        body['reasoning_effort'] = 'medium';
      }
      break;
    }
    case 'ollama': {
      body['think'] = wantOn;
      break;
    }
    case 'deepseek': {
      if (wantOff || wantOn) body['thinking'] = { type: wantOn ? 'enabled' : 'disabled' };
      const effort = capability.parameters?.['reasoningEffort'];
      if (wantOn && effort !== undefined) body['reasoning_effort'] = effort;
      if (wantOn) delete body['temperature'];
      break;
    }
    case 'qwen': {
      if (wantOff) {
        body['enable_thinking'] = false;
      } else if (wantOn) {
        body['enable_thinking'] = true;
      }
      break;
    }
    case 'zhipu': {
      if (wantOff) {
        body['thinking'] = { type: 'disabled' };
      } else if (wantOn) {
        body['thinking'] = { type: 'enabled' };
      }
      break;
    }
    case 'moonshot': {
      // Kimi OpenAI-compat: do not send unknown fields unless explicitly configured.
      if (capability.thinkingOffValue) {
        if (wantOff) applyCustomOff(body, capability);
        else if (wantOn) body['enable_thinking'] = true;
      }
      break;
    }
    case 'minimax': {
      if (capability.thinkingOffValue || capability.supportsDisableThinking) {
        if (wantOff) {
          body['enable_thinking'] = false;
        } else if (wantOn) {
          body['enable_thinking'] = true;
        }
      }
      break;
    }
    case 'openai_compatible':
    case 'custom':
    case 'mock':
    default: {
      // Strict: only apply when user/capability explicitly configured a control mode.
      // Never dump enable_thinking onto arbitrary OpenAI-compatible endpoints (breaks Gemini etc.).
      if (capability.thinkingControl === 'openai_effort') {
        if (wantOff) {
          body['reasoning_effort'] = capability.thinkingOffValue || 'none';
        } else if (wantOn) {
          body['reasoning_effort'] = 'medium';
        }
      } else if (capability.thinkingControl === 'ollama_think') {
        body['think'] = wantOn;
      } else if (
        capability.thinkingControl === 'custom' &&
        capability.thinkingOffValue
      ) {
        if (wantOff) applyCustomOff(body, capability);
      }
      // else: no body mutation — use prompt suppress only
      break;
    }
  }

  // Never leave empty bot_setting / junk
  if (body['bot_setting'] === undefined) {
    delete body['bot_setting'];
  }
}

function applyCustomOff(
  body: Record<string, unknown>,
  capability: ModelCapability,
): void {
  const v = capability.thinkingOffValue;
  if (!v) return;
  if (v.includes('=')) {
    const [k, ...rest] = v.split('=');
    const val = rest.join('=');
    body[k!.trim()] =
      val === 'true' ? true : val === 'false' ? false : val;
  } else if (v === 'false' || v === 'true') {
    body['enable_thinking'] = v === 'true';
  } else {
    body['reasoning_effort'] = v;
  }
}

/** Extract reasoning text from one SSE/NDJSON payload (vendor variants). */
export function extractReasoningFromChunk(
  data: Record<string, unknown>,
  style: RequestStyle,
): string {
  if (style === 'anthropic_messages') {
    if (data['type'] === 'content_block_delta') {
      const delta = data['delta'] as Record<string, unknown> | undefined;
      if (
        delta?.['type'] === 'thinking_delta' ||
        delta?.['type'] === 'reasoning_delta'
      ) {
        return String(delta['thinking'] || delta['text'] || '');
      }
    }
    return '';
  }

  if (style === 'gemini_native') {
    const candidates = data['candidates'] as
      | Array<{ content?: { parts?: Array<Record<string, unknown>> } }>
      | undefined;
    const parts = candidates?.[0]?.content?.parts;
    if (!Array.isArray(parts)) return '';
    return parts
      .filter((p) => p['thought'] === true && typeof p['text'] === 'string')
      .map((p) => p['text'] as string)
      .join('');
  }

  if (style === 'ollama_native') {
    const msg = data['message'] as Record<string, unknown> | undefined;
    return typeof msg?.['thinking'] === 'string' ? msg['thinking'] : '';
  }

  const choices = data['choices'] as
    | Array<{ delta?: Record<string, unknown> }>
    | undefined;
  const delta = choices?.[0]?.delta ?? {};
  return String(
    delta['reasoning_content'] ||
    delta['reasoning'] ||
    delta['reasoning_text'] ||
    delta['thought'] ||
    '',
  );
}

export function extractTextFromChunk(
  data: Record<string, unknown>,
  style: RequestStyle,
): string {
  if (style === 'anthropic_messages') {
    if (data['type'] === 'content_block_delta') {
      const delta = data['delta'] as Record<string, unknown> | undefined;
      if (delta?.['type'] === 'text_delta') {
        return String(delta['text'] || '');
      }
    }
    return '';
  }

  if (style === 'gemini_native') {
    const candidates = data['candidates'] as
      | Array<{ content?: { parts?: Array<Record<string, unknown>> } }>
      | undefined;
    const parts = candidates?.[0]?.content?.parts;
    if (!Array.isArray(parts)) return '';
    return parts
      .filter((p) => p['thought'] !== true && typeof p['text'] === 'string')
      .map((p) => p['text'] as string)
      .join('');
  }

  if (style === 'ollama_native') {
    const msg = data['message'] as Record<string, unknown> | undefined;
    return typeof msg?.['content'] === 'string' ? msg['content'] : '';
  }

  const choices = data['choices'] as
    | Array<{ delta?: Record<string, unknown> }>
    | undefined;
  return String(choices?.[0]?.delta?.['content'] || '');
}
