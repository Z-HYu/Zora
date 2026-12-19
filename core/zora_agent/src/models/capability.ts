/** Model provider + thinking capability (see docs/agent-task-routing.md). */

export type ModelProvider =
  | "mock"
  | "openai"
  | "openai_compatible"
  | "anthropic"
  | "gemini"
  | "ollama"
  | "custom"
  | "zhipu"
  | "deepseek"
  | "qwen"
  | "moonshot"
  | "minimax"
  | "siliconflow"
  | "volcengine"
  | "xai"
  | "together";

export type ThinkingControl =
  | "none"
  | "deepseek_thinking"
  | "openai_effort"
  | "anthropic_thinking"
  | "ollama_think"
  | "custom";

export type DefaultThinking = "off" | "auto" | "on";

export type ModelPurpose = "chat" | "image_generation" | "embedding";

export function parsePurpose(raw?: unknown): ModelPurpose {
  const s = String(raw ?? "chat").trim().toLowerCase();
  if (s === "image_generation" || s === "embedding") return s;
  return "chat";
}

export interface ModelCapability {
  parameters?: import("./registry").Parameters;
  provider: ModelProvider;
  supportsThinking: boolean;
  supportsDisableThinking: boolean;
  thinkingControl: ThinkingControl;
  thinkingOffValue?: string | null;
  defaultThinking: DefaultThinking;
}

export const DEFAULT_CAPABILITY: ModelCapability = {
  provider: "openai_compatible",
  supportsThinking: false,
  supportsDisableThinking: false,
  thinkingControl: "none",
  thinkingOffValue: null,
  defaultThinking: "off"
};

/** Presets when user picks a provider in UI / model.add defaults. */
export function capabilityPresetFor(provider: ModelProvider): ModelCapability {
  switch (provider) {
    case "mock":
      return {
        provider: "mock",
        supportsThinking: true,
        supportsDisableThinking: true,
        thinkingControl: "none",
        defaultThinking: "auto"
      };
    case "openai":
      return {
        provider: "openai",
        supportsThinking: true,
        supportsDisableThinking: true,
        thinkingControl: "openai_effort",
        thinkingOffValue: "none",
        defaultThinking: "auto"
      };
    case "anthropic":
      return {
        provider: "anthropic",
        supportsThinking: true,
        supportsDisableThinking: true,
        thinkingControl: "anthropic_thinking",
        thinkingOffValue: null,
        defaultThinking: "auto"
      };
    case "ollama":
      return {
        provider: "ollama",
        supportsThinking: true,
        supportsDisableThinking: true,
        thinkingControl: "ollama_think",
        thinkingOffValue: "false",
        defaultThinking: "off"
      };
    case "gemini":
      return {
        provider: "gemini",
        supportsThinking: true,
        supportsDisableThinking: false,
        thinkingControl: "none",
        defaultThinking: "auto"
      };
    case "deepseek":
      return {
        provider: "deepseek",
        supportsThinking: true,
        supportsDisableThinking: true,
        thinkingControl: "deepseek_thinking",
        thinkingOffValue: "disabled",
        defaultThinking: "auto"
      };
    case "qwen":
      return {
        provider: "qwen",
        supportsThinking: true,
        supportsDisableThinking: true,
        thinkingControl: "custom",
        thinkingOffValue: "enable_thinking=false",
        defaultThinking: "auto"
      };
    case "zhipu":
      return {
        provider: "zhipu",
        supportsThinking: true,
        supportsDisableThinking: true,
        thinkingControl: "custom",
        defaultThinking: "auto"
      };
    case "moonshot":
      return {
        provider: "moonshot",
        supportsThinking: true,
        supportsDisableThinking: true,
        thinkingControl: "custom",
        thinkingOffValue: "enable_thinking=false",
        defaultThinking: "auto"
      };
    case "minimax":
      return {
        provider: "minimax",
        supportsThinking: true,
        supportsDisableThinking: true,
        thinkingControl: "custom",
        thinkingOffValue: "enable_thinking=false",
        defaultThinking: "auto"
      };
    default:
      return { ...DEFAULT_CAPABILITY, provider };
  }
}

export function parseProvider(raw: unknown): ModelProvider {
  const s = String(raw ?? "openai_compatible");
  const allowed: ModelProvider[] = [
    "mock",
    "openai",
    "openai_compatible",
    "anthropic",
    "gemini",
    "ollama",
    "custom",
    "zhipu",
    "deepseek",
    "qwen",
    "moonshot",
    "minimax",
    "siliconflow",
    "volcengine",
    "xai",
    "together"
  ];
  return (allowed.includes(s as ModelProvider) ? s : "openai_compatible") as ModelProvider;
}

export function mergeCapability(
  partial: Partial<ModelCapability> & { provider?: string }
): ModelCapability {
  const provider = parseProvider(partial.provider);
  const base = capabilityPresetFor(provider);
  return {
    provider,
    supportsThinking: partial.supportsThinking ?? base.supportsThinking,
    supportsDisableThinking:
      partial.supportsDisableThinking ?? base.supportsDisableThinking,
    thinkingControl: (partial.thinkingControl as ThinkingControl) ?? base.thinkingControl,
    thinkingOffValue:
      partial.thinkingOffValue !== undefined
        ? partial.thinkingOffValue
        : base.thinkingOffValue,
    defaultThinking: (partial.defaultThinking as DefaultThinking) ?? base.defaultThinking
  };
}

export function capabilityFromRow(row: {
  provider?: string | null;
  supportsThinking?: number | null;
  supportsDisableThinking?: number | null;
  thinkingControl?: string | null;
  thinkingOffValue?: string | null;
  defaultThinking?: string | null;
}): ModelCapability {
  return mergeCapability({
    provider: (row.provider as ModelProvider) ?? "openai_compatible",
    supportsThinking: row.supportsThinking === 1,
    supportsDisableThinking: row.supportsDisableThinking === 1,
    thinkingControl: (row.thinkingControl as ThinkingControl) || undefined,
    thinkingOffValue: row.thinkingOffValue,
    defaultThinking: (row.defaultThinking as DefaultThinking) || undefined
  });
}
