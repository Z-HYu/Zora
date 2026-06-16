import type { ModelBackend, ModelRequest, ModelStreamEvent } from "./types";

export class OpenAICompatibleBackend implements ModelBackend {
  type = "openai-compatible" as const;

  constructor(
    public id: string,
    public name: string,
    public endpoint: string,
    public apiKey: string,
    public modelId: string
  ) {}

  async *generateStream(request: ModelRequest): AsyncGenerator<ModelStreamEvent, void, unknown> {
    try {
      // Normalize endpoint trailing slashes
      const baseUrl = this.endpoint.endsWith("/") ? this.endpoint.slice(0, -1) : this.endpoint;
      const isAnthropic = baseUrl.includes("anthropic.com") || this.name.toLowerCase().includes("anthropic");

      let url = `${baseUrl}/chat/completions`;
      let headers: Record<string, string> = {
        "Content-Type": "application/json",
        "Authorization": `Bearer ${this.apiKey}`
      };
      let body: any = {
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
        // Extract system prompt if present, map roles to user/assistant only
        const systemMessage = request.messages.find(m => m.role === "system");
        const userAssistantMessages = request.messages.filter(m => m.role !== "system");
        body = {
          model: this.modelId,
          messages: userAssistantMessages.map(m => ({
            role: m.role === "assistant" ? "assistant" : "user",
            content: m.content
          })),
          system: systemMessage ? systemMessage.content : undefined,
          max_tokens: 4096,
          stream: true,
          temperature: request.temperature ?? 0.7
        };
      }

      const response = await fetch(url, {
        method: "POST",
        headers,
        body: JSON.stringify(body)
      });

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
              const data = JSON.parse(cleaned.slice(6));
              let chunkText = "";
              if (isAnthropic) {
                if (data.type === "content_block_delta" && data.delta?.type === "text_delta") {
                  chunkText = data.delta.text || "";
                }
              } else {
                chunkText = data.choices?.[0]?.delta?.content || "";
              }
              if (chunkText) {
                yield { text: chunkText, done: false };
              }
            } catch (e) {
              // Wait for more data buffer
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
