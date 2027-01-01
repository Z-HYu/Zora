import type { RequestStyle } from '../request-style';
import type { ToolCallingAdapter } from './types';
import * as openai from './protocols/openai/input';
import * as anthropic from './protocols/anthropic/input';
import * as gemini from './protocols/gemini/input';
import * as ollama from './protocols/ollama/input';
import { createParser as openAIParser } from './protocols/openai/output';
import { createParser as anthropicParser } from './protocols/anthropic/output';
import { createParser as geminiParser } from './protocols/gemini/output';
import { createParser as ollamaParser } from './protocols/ollama/output';

/** 同一端点的请求和响应共用一套协议，解析状态由每次请求单独创建。 */
export const toolCallingAdapters = {
  openai_chat: { ...openai, createParser: openAIParser },
  anthropic_messages: { ...anthropic, createParser: anthropicParser },
  gemini_native: { ...gemini, createParser: geminiParser },
  ollama_native: { ...ollama, createParser: ollamaParser },
} satisfies Record<RequestStyle, ToolCallingAdapter>;
