import { t } from "../i18n/locale";
import type { ImageEndpointConfig } from "./image/types";
import { geminiAspectRatio } from "./image/geminiRatios";
import { modelProperties, validateParameters, type Parameters } from "./registry";

function imageProperties(model: ImageEndpointConfig) {
  return modelProperties({ ...model, purpose: "image_generation" });
}

export function imageToolSchema(model: ImageEndpointConfig | null) {
  const properties = model ? imageProperties(model) : {};
  for (const [key, value] of Object.entries(model?.parameters ?? {})) {
    if (properties[key]) properties[key] = { ...properties[key], default: value };
  }
  return {
    type: "object", additionalProperties: false,
    properties: {
      prompt: { type: "string", minLength: 1, description: t("argument.imagePrompt") },
      ...properties
    },
    required: ["prompt"]
  };
}

/** An explicit pixel requirement originates with the user, not a model-invented tool argument. */
export function requestedImageSize(text: string): string | undefined {
  const match = /\b([1-9]\d{1,4})\s*[x×*]\s*([1-9]\d{1,4})\b/i.exec(text);
  if (!match || /大约|近似|不限|左右|approx|roughly/i.test(text)) return undefined;
  return match[1] + "x" + match[2];
}

export function resolveImageParameters(model: ImageEndpointConfig, input: Record<string, unknown>, exactSize?: string) {
  const properties = imageProperties(model);
  const requested = { ...input };
  const options = { ...input };
  const warnings: string[] = [];
  if (properties["aspectRatio"]) {
    const resolutions = properties["aspectRatio"].resolutions;
    if (exactSize) {
      const match = Object.entries(resolutions ?? {}).find(([, value]) => value === exactSize);
      if (!match) {
        throw new Error(t("image.exact", exactSize,
          (resolutions ? Object.values(resolutions) : properties["aspectRatio"].enum ?? []).join(t("list.separator"))));
      }
      options["aspectRatio"] = match[0];
      delete options["size"];
    }
    // Accept the legacy pixel argument for old clients. New tool schemas expose only ratios.
    if (options["size"] !== undefined) {
      if (options["aspectRatio"] !== undefined) throw new Error(t("image.conflict"));
      if (typeof options["size"] !== "string") throw new Error(t("image.dimensions"));
      options["aspectRatio"] = geminiAspectRatio(undefined, options["size"], properties["aspectRatio"].enum);
      delete options["size"];
      warnings.push("SIZE_MAPPED_TO_ASPECT_RATIO");
    }
    if (options["quality"] !== undefined) {
      if (typeof options["quality"] !== "string") throw new Error(t("image.qualityType"));
      delete options["quality"];
      warnings.push("QUALITY_UNSUPPORTED");
    }
    if (!properties["count"] && options["count"] === 1) delete options["count"];
  } else if (exactSize) {
    options["size"] = exactSize;
  }
  const defaults: Parameters = {};
  for (const [key, field] of Object.entries(properties)) {
    if (field.default !== undefined) defaults[key] = field.default;
  }
  const resolved = validateParameters(properties, { ...defaults, ...model.parameters, ...options });
  const expectedSize = properties["aspectRatio"]?.resolutions?.[String(resolved["aspectRatio"])] ??
    (resolved["size"] !== "auto" ? resolved["size"] : undefined);
  const [width, height] = String(expectedSize ?? "").split("x").map(Number);
  return {
    resolved,
    layout: {
      ...(width && height ? { width, height } : {}),
      ...(resolved["aspectRatio"] ? { aspect_ratio: resolved["aspectRatio"] } : {}),
      count: resolved["count"] ?? 1
    },
    trace(actual: { width?: number; height?: number; count: number }) {
      const notes = [...warnings];
      if (expectedSize && actual.width && actual.height && expectedSize !== actual.width + "x" + actual.height) {
        notes.push("OUTPUT_SIZE_MISMATCH");
      }
      if (actual.count !== (resolved["count"] ?? 1)) notes.push("OUTPUT_COUNT_MISMATCH");
      return { requested: exactSize ? { ...requested, exactSize } : requested, resolved, actual, warnings: notes };
    }
  };
}

/** Preview the same provider defaults, exact size and legacy mapping as dispatch. */
export function imageLayoutForRequest(
  model: ImageEndpointConfig | null, input: unknown, exactSize?: string
) {
  if (!model || !input || typeof input !== "object" || Array.isArray(input)) return undefined;
  const { prompt: _, ...parameters } = input as Record<string, unknown>;
  try {
    return resolveImageParameters(model, parameters, exactSize).layout;
  } catch {
    // Validation errors belong to the normal tool.failed event, not the run loop.
    return undefined;
  }
}
