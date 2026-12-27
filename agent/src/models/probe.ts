import { fetchModel } from "./transport";
import { t } from "../i18n/locale";
/**
 * In-memory model.test probes. Must pass before model.add.
 */

import { MockBackend } from "./mock";
import { OpenAICompatibleBackend } from "./openai";
import {
  mergeCapability,
  parseProvider,
  parsePurpose,
  type ModelCapability,
  type ModelProvider
} from "./capability";
import { createImageProvider } from "./image";
import type { ModelBackend } from "./types";
import { parameterSchema } from "./registry";
import { inferProviderFromEndpoint } from "./adapters/thinking";

const PROBE_TTL_MS = 20 * 60 * 1000;

export interface ModelTestInput {
  name?: string;
  provider?: string;
  purpose?: string;
  generateSample?: boolean;
  endpoint: string;
  apiKey: string;
  modelId: string;
  thinkingControl?: string;
  thinkingOffValue?: string | null;
  /** When editing, resolve empty apiKey from this stored endpoint. */
  existingId?: string;
}

export interface ProbeRecord {
  probeId: string;
  createdAt: number;
  expiresAt: number;
  ok: boolean;
  fingerprint: string;
  capability: ModelCapability;
  checks: Record<string, unknown>;
  latencyMs: number;
  error?: { code: string; message: string };
}

const probes = new Map<string, ProbeRecord>();

function fingerprint(input: {
  provider: string;
  purpose: string;
  endpoint: string;
  apiKey: string;
  modelId: string;
}): string {
  return [
    input.provider,
    input.purpose,
    input.endpoint.trim(),
    input.modelId.trim(),
    // hash-ish key without storing raw forever in logs
    input.apiKey.length + ":" + input.apiKey.slice(0, 4)
  ].join("|");
}

function newProbeId(): string {
  return `probe_${Date.now().toString(36)}_${Math.random().toString(36).slice(2, 10)}`;
}

function makeBackend(input: ModelTestInput, provider: ModelProvider): ModelBackend {
  if (provider === "mock" || input.endpoint === "local" || input.modelId === "mock") {
    return new MockBackend();
  }
  const id = `probe_backend_${Date.now().toString(36)}`;
  return new OpenAICompatibleBackend(
    id,
    input.name || "probe",
    input.endpoint,
    input.apiKey,
    input.modelId,
    provider
  );
}

async function collectShort(
  backend: ModelBackend,
  capability: ModelCapability,
  userText: string,
  opts?: { system?: string; thinking?: "on" | "off" }
): Promise<{ text: string; hadReasoning: boolean; controlSent?: boolean; error?: string }> {
  let text = "";
  let hadReasoning = false;
  let controlSent = backend.type === "mock";
  try {
    const stream = backend.generateStream({
      model: backend.id,
      messages: [
        ...(opts?.system
          ? [{ role: "system" as const, content: opts.system }]
          : []),
        { role: "user", content: userText }
      ],
      stream: true,
      onParameters: fields => {
        controlSent = ["thinking", "enable_thinking", "think", "reasoning_effort"].some(k => k in fields);
      },
      policy: {
        complexity: "simple",
        intent: "information",
        toolMode: "none",
        allowTools: false,
        thinking: opts?.thinking ?? "auto",
        promptSuppressThinking: false,
        dropReasoningEvents: false,
        capability
      }
    });
    const deadline = Date.now() + 45_000;
    for await (const chunk of stream) {
      if (Date.now() > deadline) {
        return { text, hadReasoning, error: "TIMEOUT" };
      }
      if (chunk.error) return { text, hadReasoning, error: chunk.error };
      if (chunk.reasoning) hadReasoning = true;
      if (chunk.text) text += chunk.text;
      if (chunk.done && text) break;
    }
  } catch (e) {
    return {
      text,
      hadReasoning,
      error: e instanceof Error && e.message ? e.message : t("error.unknown")
    };
  }
  return { text: text.trim(), hadReasoning, controlSent };
}

function buildImageProbeRequest(
  endpoint: string,
  apiKey: string,
  provider: string
): { url: string; headers: Record<string, string> } {
  const raw = endpoint
    .trim()
    .replace(/\/+$/, "")
    .replace(/\/images\/generations$/i, "")
    .replace(/\/image_generation$/i, "")
    .replace(/\/services\/aigc\/text2image\/image-synthesis$/i, "");
  const lower = raw.toLowerCase();
  const key = apiKey.trim();

  if (
    provider === "qwen" ||
    lower.includes("dashscope") ||
    lower.includes("maas.aliyuncs.com")
  ) {
    let origin = raw;
    try {
      origin = new URL(raw).origin;
    } catch {
      origin = raw.replace(/\/(api\/v1|compatible-mode\/v1)$/i, "");
    }
    return {
      url: `${origin}/compatible-mode/v1/models`,
      headers: { Authorization: `Bearer ${key}` }
    };
  }

  if (
    lower.includes("generativelanguage.googleapis.com") &&
    !lower.includes("/openai")
  ) {
    let root = raw.replace(/\/models\/[^/]+(?::generateContent)?$/i, "");
    if (!/\/v1(?:beta)?$/i.test(root)) {
      root = `${root}/v1beta`;
    }
    return {
      url: `${root}/models`,
      headers: { "x-goog-api-key": key }
    };
  }

  return {
    url: `${raw}/models`,
    headers: { Authorization: `Bearer ${key}` }
  };
}

export async function runModelTest(input: ModelTestInput): Promise<{
  type: "model.test_response";
  payload: Record<string, unknown>;
}> {
  const started = Date.now();
  const provider = parseProvider(input.provider);
  const purpose = parsePurpose(input.purpose);
  let capability = mergeCapability({
    provider: inferProviderFromEndpoint(input.endpoint ?? "", provider),
    thinkingControl: input.thinkingControl as ModelCapability["thinkingControl"],
    thinkingOffValue: input.thinkingOffValue
  });

  if (!input.endpoint?.trim() || !input.modelId?.trim()) {
    return {
      type: "model.test_response",
      payload: {
        ok: false,
        error: { code: "INVALID_INPUT", message: t("model.endpoint") }
      }
    };
  }
  const isMockImage =
    purpose === "image_generation" &&
    (provider === "mock" ||
      input.endpoint.trim().toLowerCase() === "local" ||
      input.modelId.trim() === "mock-image");
  if (provider !== "mock" && !isMockImage && !input.apiKey?.trim()) {
    return {
      type: "model.test_response",
      payload: {
        ok: false,
        error: { code: "INVALID_INPUT", message: t("model.key") }
      }
    };
  }

  const checks: Record<string, unknown> = {};

  if (purpose === "image_generation") {
    if (isMockImage) {
      checks["connectivity"] = { ok: true, mode: "mock_image" };
    } else {
      const probeReq = buildImageProbeRequest(input.endpoint, input.apiKey, provider);
      const controller = new AbortController();
      const timer = setTimeout(() => controller.abort(), 20_000);
      try {
        const res = await fetchModel(probeReq.url, {
          method: "GET",
          headers: probeReq.headers,
          signal: controller.signal
        });
        if (res.status === 401 || res.status === 403) {
          return {
            type: "model.test_response",
            payload: {
              ok: false,
              latency_ms: Date.now() - started,
              checks: { connectivity: { ok: false, status: res.status } },
              error: {
                code: "UNAUTHORIZED",
                message: t("model.auth", res.status)
              }
            }
          };
        }
        if (res.status >= 500) {
          return {
            type: "model.test_response",
            payload: {
              ok: false,
              latency_ms: Date.now() - started,
              checks: { connectivity: { ok: false, status: res.status } },
              error: {
                code: "CONNECTIVITY_FAILED",
                message: t("model.upstream", res.status)
              }
            }
          };
        }
        checks["connectivity"] =
          res.ok
            ? { ok: true, auth_verified: true }
            : { ok: true, auth_verified: false, detail: "models_endpoint_unavailable" };
      } catch (e) {
        const msg = e instanceof Error && e.message ? e.message : t("error.unknown");
        const timedOut = controller.signal.aborted;
        return {
          type: "model.test_response",
          payload: {
            ok: false,
            latency_ms: Date.now() - started,
            checks: { connectivity: { ok: false, detail: msg } },
            error: {
              code: timedOut ? "TIMEOUT" : "CONNECTIVITY_FAILED",
              message: timedOut ? t("model.timeout") : msg
            }
          }
        };
      } finally {
        clearTimeout(timer);
      }
    }

    if (input.generateSample === true) {
      const sampleController = new AbortController();
      const sampleTimer = setTimeout(() => sampleController.abort(), 90_000);
      try {
        const imgProvider = createImageProvider(
          {
            provider,
            endpoint: input.endpoint,
            apiKey: input.apiKey || "",
            modelId: input.modelId
          },
          "allow_cloud"
        );
        const imgs = await imgProvider.generate(
          {
            prompt: "a minimal blue circle on white background",
            size: "1024x1024",
            count: 1
          },
          sampleController.signal
        );
        const first = imgs[0];
        checks["sample_image"] = {
          ok: true,
          mime: first?.mime,
          width: first?.width,
          height: first?.height,
          bytes: first?.data.byteLength ?? 0
        };
      } catch (e) {
        const msg = e instanceof Error && e.message ? e.message : t("error.unknown");
        return {
          type: "model.test_response",
          payload: {
            ok: false,
            latency_ms: Date.now() - started,
            checks: { ...checks, sample_image: { ok: false, detail: msg } },
            error: {
              code: msg.includes("401") || msg.includes("403") ? "UNAUTHORIZED" : "IMAGE_GENERATION_FAILED",
              message: sampleController.signal.aborted ? t("model.sampleTimeout") : msg
            }
          }
        };
      } finally {
        clearTimeout(sampleTimer);
      }
    }

    const probeId = newProbeId();
    const now = Date.now();
    const fp = fingerprint({
      provider,
      purpose,
      endpoint: input.endpoint,
      apiKey: input.apiKey || "",
      modelId: input.modelId
    });
    const imgCapability = mergeCapability({
      provider,
      supportsThinking: false,
      supportsDisableThinking: false,
      thinkingControl: "none",
      defaultThinking: "off"
    });
    const record: ProbeRecord = {
      probeId,
      createdAt: now,
      expiresAt: now + PROBE_TTL_MS,
      ok: true,
      fingerprint: fp,
      capability: imgCapability,
      checks,
      latencyMs: now - started
    };
    probes.set(probeId, record);
    for (const [id, p] of probes) {
      if (p.expiresAt < now) probes.delete(id);
    }
    return {
      type: "model.test_response",
      payload: {
        ok: true,
        probe_id: probeId,
        purpose,
        expires_at: record.expiresAt,
        latency_ms: record.latencyMs,
        checks,
        capability: {
          provider: imgCapability.provider,
          parameter_schema: parameterSchema(input, imgCapability),
          supports_thinking: false,
          supports_disable_thinking: false,
          thinking_control: "none",
          thinking_off_value: null,
          default_thinking: "off"
        }
      }
    };
  }

  const backend = makeBackend(input, provider);

  // T1 + T2: connectivity + streaming
  const t1 = await collectShort(backend, capability, "ping", {
    system: "Reply with exactly: ok"
  });
  if (t1.error || !t1.text) {
    return {
      type: "model.test_response",
      payload: {
        ok: false,
        latency_ms: Date.now() - started,
        checks: {
          connectivity: { ok: false, detail: t1.error || "empty_response" },
          streaming: { ok: false }
        },
        error: {
          code: t1.error?.includes("401") || t1.error?.toLowerCase().includes("auth")
            ? "UNAUTHORIZED"
            : t1.error === "TIMEOUT"
              ? "TIMEOUT"
              : "CONNECTIVITY_FAILED",
          message: t1.error === "TIMEOUT" ? t("model.probeTimeout") : t1.error || t("model.empty")
        }
      }
    };
  }
  checks["connectivity"] = { ok: true };
  checks["streaming"] = { ok: true };
  checks["sample_reply"] = t1.text.slice(0, 200);

  // Use the same prompt in both arms. HTTP success alone cannot prove that a
  // gateway applied a thinking switch, especially when both replies are silent.
  const canToggle = capability.supportsDisableThinking || capability.thinkingControl !== "none";
  const question = "What is 17 times 23? Reply with the number only.";
  const t3 = await collectShort(backend, capability, question, canToggle ? { thinking: "on" } : {});
  const thinkingObserved = t3.hadReasoning;
  checks["thinking_observed"] = thinkingObserved;
  if (thinkingObserved) {
    capability = { ...capability, supportsThinking: true };
  }

  // T4: disable thinking — best-effort; failure only updates capability
  if (canToggle) {
    const t4 = await collectShort(backend, capability, question, { thinking: "off" });
    const baseline = !t3.error && !!t3.text && t3.hadReasoning;
    // Anthropic disables the opt-in feature by omitting the thinking object.
    const controlSent = t4.controlSent || (t3.controlSent && capability.provider === "anthropic");
    const disableSupported = baseline && !!controlSent && !t4.error && !!t4.text && !t4.hadReasoning;
    checks["disable_thinking"] = {
      ok: disableSupported,
      supported: disableSupported,
      reasoning_observed: t4.hadReasoning,
      detail: t4.error || (!t4.text ? "empty_response" : t4.hadReasoning ? "reasoning_still_observed"
        : !controlSent ? "no_control_sent" : !baseline ? "inconclusive_baseline" : "verified")
    };
    capability = {
      ...capability,
      supportsDisableThinking: disableSupported
    };
  } else {
    checks["disable_thinking"] = {
      ok: true,
      supported: false,
      detail: "provider_default_no_disable"
    };
    capability = { ...capability, supportsDisableThinking: false };
  }

  // T5: simple task simulation
  const t5 = await collectShort(backend, capability, "hi", {
    system:
      "You are a brief assistant. 【简单任务】无需深度思考，直接简短回答。Reply in one short sentence."
  });
  if (t5.error || !t5.text) {
    return {
      type: "model.test_response",
      payload: {
        ok: false,
        latency_ms: Date.now() - started,
        checks: {
          ...checks,
          simple_task: { ok: false, detail: t5.error || "empty" }
        },
        error: {
          code: "SIMPLE_TASK_FAILED",
          message: t5.error === "TIMEOUT" ? t("model.probeTimeout") : t5.error || t("model.simple")
        }
      }
    };
  }
  checks["simple_task"] = { ok: true, sample: t5.text.slice(0, 120) };

  const probeId = newProbeId();
  const now = Date.now();
  const fp = fingerprint({
    provider,
    purpose,
    endpoint: input.endpoint,
    apiKey: input.apiKey || "",
    modelId: input.modelId
  });
  const record: ProbeRecord = {
    probeId,
    createdAt: now,
    expiresAt: now + PROBE_TTL_MS,
    ok: true,
    fingerprint: fp,
    capability,
    checks,
    latencyMs: now - started
  };
  probes.set(probeId, record);
  // GC expired
  for (const [id, p] of probes) {
    if (p.expiresAt < now) probes.delete(id);
  }

  return {
    type: "model.test_response",
    payload: {
      ok: true,
      probe_id: probeId,
      purpose,
      expires_at: record.expiresAt,
      latency_ms: record.latencyMs,
      checks,
      capability: {
        provider: capability.provider,
        parameter_schema: parameterSchema(input, capability),
        supports_thinking: capability.supportsThinking,
        supports_disable_thinking: capability.supportsDisableThinking,
        thinking_control: capability.thinkingControl,
        thinking_off_value: capability.thinkingOffValue ?? null,
        default_thinking: capability.defaultThinking
      }
    }
  };
}

export type AddProbeError =
  | "PROBE_REQUIRED"
  | "PROBE_EXPIRED"
  | "PROBE_MISMATCH"
  | "PROBE_FAILED";

export function validateProbeForAdd(input: {
  probeId?: string;
  provider: string;
  purpose?: string;
  endpoint: string;
  apiKey: string;
  modelId: string;
}): { ok: true; capability: ModelCapability } | { ok: false; code: AddProbeError; message: string } {
  if (!input.probeId) {
    return { ok: false, code: "PROBE_REQUIRED", message: t("model.test") };
  }
  const rec = probes.get(input.probeId);
  if (!rec) {
    return { ok: false, code: "PROBE_REQUIRED", message: t("model.probeInvalid") };
  }
  if (!rec.ok) {
    return { ok: false, code: "PROBE_FAILED", message: t("model.probeFailed") };
  }
  if (rec.expiresAt < Date.now()) {
    probes.delete(input.probeId);
    return { ok: false, code: "PROBE_EXPIRED", message: t("model.probeExpired") };
  }
  const fp = fingerprint({
    provider: parseProvider(input.provider),
    purpose: parsePurpose(input.purpose),
    endpoint: input.endpoint,
    apiKey: input.apiKey || "",
    modelId: input.modelId
  });
  if (fp !== rec.fingerprint) {
    return {
      ok: false,
      code: "PROBE_MISMATCH",
      message: t("model.probeChanged")
    };
  }
  return { ok: true, capability: rec.capability };
}
