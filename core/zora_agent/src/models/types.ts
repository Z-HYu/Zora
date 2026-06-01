export type ContentPart = 
  | { type: "text"; text: string }
  | { type: "image"; image_url: { url: string } };

export interface ModelMessage {
  role: "user" | "assistant" | "system";
  content: string | ContentPart[];
}

export interface ModelRequest {
  model: string;
  messages: ModelMessage[];
  temperature?: number;
  stream?: boolean;
}

export interface ModelStreamEvent {
  text?: string;
  done: boolean;
  error?: string;
}

export interface ModelBackend {
  id: string;
  name: string;
  type: "mock" | "openai-compatible";
  generateStream(request: ModelRequest): AsyncGenerator<ModelStreamEvent, void, unknown>;
}
