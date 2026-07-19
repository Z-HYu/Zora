import type { ModelBackend, ModelRequest, ModelStreamEvent } from "./types";
import type { ModelProvider } from "./capability";
import {
  applyThinkingToRequestBody,
  extractReasoningFromChunk,
  extractTextFromChunk,
  type RequestStyle
} from "./adapters/thinking";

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
        const systemMessage = request.messages.find((m) => m.role === "system");
        const userAssistantMessages = request.messages.filter(
          (m) => m.role !== "system"
        );
        body = {
          model: this.modelId,
          messages: userAssistantMessages.map((m) => ({
            role: m.role === "assistant" ? "assistant" : "user",
            content: m.content
          })),
          system: systemMessage ? systemMessage.content : undefined,
          max_tokens: 4096,
          stream: true,
          temperature: request.temperature ?? 0.7
        };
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
