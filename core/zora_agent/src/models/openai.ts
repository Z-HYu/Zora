import type {
  ContentPart,
  ModelBackend,
  ModelRequest,
  ModelStreamEvent
} from "./types";
import type { ModelProvider } from "./capability";
import {
  applyThinkingToRequestBody,
  extractReasoningFromChunk,
  extractTextFromChunk,
  type RequestStyle
} from "./adapters/thinking";

function extractSystemText(content: string | ContentPart[]): string {
  if (typeof content === "string") return content.trim();
  return content
    .map((p) => (p.type === "text" ? p.text : ""))
    .filter(Boolean)
    .join("\n")
    .trim();
}

function mergeAnthropicContent(
  a: string | ContentPart[],
  b: string | ContentPart[]
): string | ContentPart[] {
  if (typeof a === "string" && typeof b === "string") {
    return `${a}\n\n${b}`;
  }
  const toParts = (c: string | ContentPart[]): ContentPart[] =>
    typeof c === "string" ? [{ type: "text", text: c }] : c;
  return [...toParts(a), ...toParts(b)];
}

/**
 * Builds an Anthropic `/messages` payload that preserves ALL system segments
 * (e.g. static prompt + rolling compaction summary) and merges consecutive
 * same-role turns so multi-part user context never triggers role alternation errors.
 */
export function buildAnthropicPayload(
  modelId: string,
  request: ModelRequest
): Record<string, unknown> {
  const systemParts = request.messages
    .filter((m) => m.role === "system")
    .map((m) => extractSystemText(m.content))
    .filter(Boolean);

  const mergedMessages: Array<{
    role: "user" | "assistant";
    content: string | ContentPart[];
  }> = [];

  for (const m of request.messages) {
    if (m.role === "system") continue;
    const role: "user" | "assistant" =
      m.role === "assistant" ? "assistant" : "user";
    const last = mergedMessages[mergedMessages.length - 1];
    if (last && last.role === role) {
      last.content = mergeAnthropicContent(last.content, m.content);
    } else {
      mergedMessages.push({ role, content: m.content });
    }
  }

  return {
    model: modelId,
    messages: mergedMessages,
    system: systemParts.length > 0 ? systemParts.join("\n\n") : undefined,
    max_tokens: 4096,
    stream: true,
    temperature: request.temperature ?? 0.7
  };
}

export class OpenAICompatibleBackend implements ModelBackend {
  type = "openai-compatible" as const;

  constructor(
    public id: string,
    public name: string,
    public endpoint: string,
    public apiKey: string,
    public modelId: string,
    /** Optional provider for vendor thinking params (overrides policy when set). */
    public provider?: ModelProvider
  ) {}

  async *generateStream(
    request: ModelRequest
  ): AsyncGenerator<ModelStreamEvent, void, unknown> {
    try {
      const baseUrl = this.endpoint.endsWith("/")
        ? this.endpoint.slice(0, -1)
        : this.endpoint;
      const policy = request.policy;
      const provider: ModelProvider =
        this.provider ||
        policy?.capability.provider ||
        (baseUrl.includes("anthropic.com") ||
        this.name.toLowerCase().includes("anthropic")
          ? "anthropic"
          : "openai_compatible");

      const isAnthropic =
        provider === "anthropic" ||
        baseUrl.includes("anthropic.com") ||
        this.name.toLowerCase().includes("anthropic");
      const style: RequestStyle = isAnthropic
        ? "anthropic_messages"
        : "openai_chat";

      let url = `${baseUrl}/chat/completions`;
      let headers: Record<string, string> = {
        "Content-Type": "application/json",
        Authorization: `Bearer ${this.apiKey}`
      };
      let body: Record<string, unknown> = {
        model: this.modelId,
        messages: request.messages,
        stream: true,
        temperature: request.temperature ?? 0.7
      };

      if (isAnthropic) {
        url = baseUrl.endsWith("/messages") ? baseUrl : `${baseUrl}/messages`;
        headers = {
          "Content-Type": "application/json",
          "x-api-key": this.apiKey,
          "anthropic-version": "2023-06-01"
        };
        body = buildAnthropicPayload(this.modelId, request);
      }

      if (policy) {
        applyThinkingToRequestBody({
          body,
          style,
          provider,
          thinking: policy.thinking,
          capability: policy.capability,
          modelId: this.modelId,
          endpoint: this.endpoint
        });
      }

      const controller = new AbortController();
      const timeoutMs = 90_000;
      const timer = setTimeout(() => controller.abort(), timeoutMs);

      let response: Response;
      try {
        response = await fetch(url, {
          method: "POST",
          headers,
          body: JSON.stringify(body),
          signal: controller.signal
        });
      } finally {
        clearTimeout(timer);
      }

      if (!response.ok) {
        const errorText = await response.text();
        throw new Error(`Model HTTP Error: ${response.status} - ${errorText}`);
      }

      const reader = response.body?.getReader();
      if (!reader) {
        throw new Error("No response body stream found.");
      }

      const decoder = new TextDecoder();
      let buffer = "";

      while (true) {
        const { value, done } = await reader.read();
        if (done) break;

        buffer += decoder.decode(value, { stream: true });
        const lines = buffer.split("\n");
        buffer = lines.pop() || "";

        for (const line of lines) {
          const cleaned = line.trim();
          if (!cleaned) continue;
          if (cleaned === "data: [DONE]") continue;

          if (cleaned.startsWith("data: ")) {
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
      yield { done: true, error: err.message || "Unknown error" };
    }
  }
}
