import { inferProviderFromEndpoint } from "../adapters/thinking";
import { parseProvider, type ModelCapability } from "../capability";
import { geminiRatios, geminiResolutions, isOfficialGoogleHost } from "../image/geminiRatios";
import deepseek from "./deepseek/deepseek-flash.json";
import flash from "./google/gemini-2.5-flash-image.json";
import gptImage from "./openai/gpt-image-1.json";

export type Parameters = Record<string, string | number>;
export interface Parameter {
  type: string;
  title: string;
  default?: string | number;
  enum?: string[];
  minimum?: number;
  maximum?: number;
  pattern?: string;
  description?: string;
  resolutions?: Readonly<Record<string, string>>;
}
export interface ModelIdentity {
  modelId: string;
  provider?: string;
  purpose?: string;
  endpoint: string;
}
export type Properties = Record<string, Parameter>;
const count: Parameter = { type: "integer", title: "生成数量", minimum: 1, maximum: 4, default: 1 };
const size: Parameter = {
  type: "string", title: "图片尺寸", pattern: "^[1-9][0-9]{1,4}x[1-9][0-9]{1,4}$",
  default: "1024x1024", description: "宽x高，例如 1024x1024"
};
const thinking: Parameter = deepseek.parameters.thinking;

// Only expose parameters that the selected transport can actually encode.
// The same identifier behind a compatibility gateway can have a different API.
export function modelProperties(model: ModelIdentity, cap?: ModelCapability): Properties {
  const provider = inferProviderFromEndpoint(model.endpoint, parseProvider(model.provider));
  const id = model.modelId.trim().toLowerCase();
  if (model.purpose === "embedding") return {};
  if (model.purpose !== "image_generation") {
    if (provider === deepseek.provider && [deepseek.id, ...deepseek.aliases].includes(id)) {
      return deepseek.parameters;
    }
    return cap?.supportsThinking && cap.thinkingControl !== "none" ? { thinking } : {};
  }
  if (isOfficialGoogleHost(model.endpoint) && !id.startsWith("imagen-")) {
    const known = id === flash.id || id === flash.id + "-preview";
    if (!known && !/^gemini-.*image/.test(id)) return {};
    return { aspectRatio: {
      type: "string", title: "画面比例", enum: geminiRatios, default: "1:1",
      ...(known ? { resolutions: geminiResolutions } : {})
    } };
  }
  if (provider === gptImage.provider && [gptImage.id, ...gptImage.aliases].includes(id)) {
    return { ...gptImage.parameters, count };
  }
  if (provider === "minimax") {
    return { aspectRatio: {
      type: "string", title: "画面比例", enum: ["1:1", "16:9", "9:16", "4:3", "3:4", "3:2", "2:3"], default: "1:1"
    }, count };
  }
  if (provider === "xai" || (provider === "gemini" && id.startsWith("imagen-"))) return { count };
  if (provider === "zhipu") return { size };
  // Compatible endpoints keep their existing basic transport. Unknown models
  // never inherit a different model's quality tiers or thinking controls.
  return { size, count };
}

export function parameterSchema(model: ModelIdentity, cap?: ModelCapability) {
  return { type: "object", additionalProperties: false, properties: modelProperties(model, cap) };
}

export function validateParameters(properties: Properties, raw: unknown): Parameters {
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) throw new Error("参数必须为对象");
  const values: Parameters = {};
  for (const [key, value] of Object.entries(raw)) {
    const field = Object.hasOwn(properties, key) ? properties[key] : undefined;
    if (!field) throw new Error("模型不支持参数 " + key + "。可用参数 " + Object.keys(properties).join(", "));
    if (field.type === "integer") {
      if (typeof value !== "number" || !Number.isSafeInteger(value) ||
          value < field.minimum! || value > field.maximum!) {
        throw new Error(key + " 应为 " + field.minimum + " 到 " + field.maximum + " 的整数");
      }
    } else {
      if (typeof value !== "string") throw new Error(key + " 应为字符串");
      if (field.enum && !field.enum.includes(value)) throw new Error(key + " 可选值为 " + field.enum.join(", "));
      if (field.pattern && !new RegExp(field.pattern).test(value)) throw new Error(key + " " + field.description);
      if (key === "size" && field.pattern && value.split("x").some(n => +n < 64 || +n > 16384)) {
        throw new Error("图片宽高应在 64 到 16384 之间");
      }
    }
    values[key] = value;
  }
  return values;
}

export function storedParameters(model: ModelIdentity & { parametersJson?: string | null }, cap?: ModelCapability) {
  try {
    return validateParameters(modelProperties(model, cap), JSON.parse(model.parametersJson || "{}"));
  } catch {
    // An older endpoint may predate this schema. Never forward unknown fields.
    return {};
  }
}
