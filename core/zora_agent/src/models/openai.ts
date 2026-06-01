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
      const url = `${baseUrl}/chat/completions`;

      const response = await fetch(url, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Authorization": `Bearer ${this.apiKey}`
        },
        body: JSON.stringify({
          model: this.modelId,
          messages: request.messages,
          stream: true,
          temperature: request.temperature ?? 0.7
        })
      });

      if (!response.ok) {
        const errorText = await response.text();
        throw new Error(`OpenAI HTTP Error: ${response.status} - ${errorText}`);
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
              const chunkText = data.choices?.[0]?.delta?.content || "";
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
