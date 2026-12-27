export type ContentPart =
  | { type: "text"; text: string }
  | { type: "image_url"; image_url: { url: string } };

export interface ModelMessage {
  role: "user" | "assistant" | "system";
  content: string | ContentPart[];
}

import type { InferencePolicy } from "./policy";

export interface ModelRequest {
  model: string;
  messages: ModelMessage[];
  temperature?: number;
  stream?: boolean;
  signal?: AbortSignal;
  /** Routing / thinking policy for adapters */
  policy?: InferencePolicy;
  onParameters?: (fields: Record<string, unknown>) => void;
}

export interface ModelStreamEvent {
  text?: string;
  /** Visible reasoning summary chunk (not raw CoT). Maps to reasoning.message.delta. */
  reasoning?: string;
  /** Structured tool call emitted by the backend (preferred over text markers). */
  toolCall?: {
    id?: string;
    name: string;
    arguments: unknown;
  };
  done: boolean;
  error?: string;
}

export interface ModelBackend {
  id: string;
  name: string;
  type: "mock" | "openai-compatible";
  /** True only when the backend continues a final assistant message and streams its suffix. */
  readonly supportsAssistantPrefill?: boolean;
  generateStream(request: ModelRequest): AsyncGenerator<ModelStreamEvent, void, unknown>;
}
