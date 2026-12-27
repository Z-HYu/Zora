export interface ImageReference {
  mime: string;
  bytes: Uint8Array;
}

export interface ImageGenerationRequest {
  referenceImages?: readonly ImageReference[];
  prompt: string;
  size?: string;
  aspectRatio?: string;
  quality?: string;
  count?: number;
}

export interface GeneratedImage {
  data: Uint8Array;
  mime: string;
  width?: number;
  height?: number;
  revisedPrompt?: string;
}

export interface ImageEndpointConfig {
  parameters?: import("../registry").Parameters;
  id?: string;
  name?: string;
  provider: string;
  endpoint: string;
  apiKey: string;
  modelId: string;
}

export interface ImageProvider {
  generate(
    request: ImageGenerationRequest,
    signal?: AbortSignal
  ): Promise<GeneratedImage[]>;
}
