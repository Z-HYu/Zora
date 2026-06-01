import type { ModelBackend, ModelRequest, ModelStreamEvent } from "./types";

export class MockBackend implements ModelBackend {
  id = "mock-backend";
  name = "Mock Local Model";
  type = "mock" as const;

  async *generateStream(request: ModelRequest): AsyncGenerator<ModelStreamEvent, void, unknown> {
    const lastMsg = request.messages[request.messages.length - 1];
    let prompt = "Hello";
    if (typeof lastMsg.content === "string") {
      prompt = lastMsg.content;
    } else if (Array.isArray(lastMsg.content)) {
      const txtPart = lastMsg.content.find(p => p.type === "text");
      if (txtPart && "text" in txtPart) {
        prompt = txtPart.text;
      }
    }
      
    const reply = `[Mock Response] 这是对您的指令“${prompt}”的模拟回复。Zora 本地 mock 模型正在流式输出。`;
    const chunks = reply.split(/(?=。|！|，| )/);
    for (const chunk of chunks) {
      await new Promise(r => setTimeout(r, 100));
      yield { text: chunk, done: false };
    }
    yield { done: true };
  }
}
