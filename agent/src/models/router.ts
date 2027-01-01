import { t } from "../i18n/locale";
import db from "../database/db";
import { modelEndpoints } from "../database/schema";
import { and, eq } from "drizzle-orm";
import { MockBackend } from "./mock";
import { OpenAICompatibleBackend } from "./openai";
import type { ModelBackend } from "./types";
import {
  capabilityFromRow,
  mergeCapability,
  parseProvider,
  parsePurpose,
  type ModelCapability,
  type ModelProvider,
  type ModelPurpose
} from "./capability";
import type { ImageEndpointConfig } from "./image";
import { classifyEndpointNetwork, validateEndpointPrivacy } from "./networkPrivacy";
import { runModelTest, validateProbeForAdd, type ModelTestInput } from "./probe";
import { modelProperties, parameterSchema, storedParameters, validateParameters, type ModelIdentity } from "./registry";

export { classifyEndpointNetwork, validateEndpointPrivacy };
export type { ModelBackend, ModelPurpose };

function rowToCapability(r: typeof modelEndpoints.$inferSelect): ModelCapability {
  const cap = capabilityFromRow({
    provider: r.provider,
    supportsThinking: r.supportsThinking,
    supportsDisableThinking: r.supportsDisableThinking,
    thinkingControl: r.thinkingControl,
    thinkingOffValue: r.thinkingOffValue,
    defaultThinking: r.defaultThinking
  });
  // Read legacy DeepSeek rows with the current wire format without turning a
  // previous inconclusive probe into a verified one.
  if (cap.provider === "deepseek") {
    cap.thinkingControl = "deepseek_thinking";
    cap.thinkingOffValue = "disabled";
  }
  cap.parameters = storedParameters(r, cap);
  // 协议只决定本轮如何向模型提供已授权的工具，旧配置沿用提示词协议。
  const protocol = cap.parameters['toolCalling'];
  if (protocol !== undefined) cap.supportToolCalling = protocol === 'native';
  return cap;
}

function endpointParameters(model: ModelIdentity, cap: ModelCapability, raw: unknown) {
  try {
    const values = validateParameters(modelProperties(model, cap), raw === undefined ? {} : raw);
    if (values["thinking"] !== undefined) {
      cap.defaultThinking = values["thinking"] as ModelCapability["defaultThinking"];
    }
    return { ok: true as const, json: JSON.stringify(values) };
  } catch (error) {
    return { ok: false as const, code: "INVALID_MODEL_PARAMETERS", message: (error as Error).message };
  }
}

export const modelRouter = {
  getBackend(id?: string): ModelBackend {
    if (!id) return this.getActiveBackend();
    if (id === "mock-backend") return new MockBackend();
    const row = db.select().from(modelEndpoints).where(eq(modelEndpoints.id, id)).all()[0];
    if (!row || parsePurpose(row.purpose) !== "chat") return this.getActiveBackend();
    if (row.provider === "mock" || row.endpoint === "local") return new MockBackend();
    return new OpenAICompatibleBackend(
      row.id,
      row.name,
      row.endpoint,
      row.apiKey,
      row.modelId,
      (row.provider as ModelProvider) || "openai_compatible"
    );
  },

  getCapability(id?: string): ModelCapability {
    if (!id) return this.getActiveCapability();
    if (id === "mock-backend") return mergeCapability({ provider: "mock" });
    const row = db.select().from(modelEndpoints).where(eq(modelEndpoints.id, id)).all()[0];
    return row ? rowToCapability(row) : this.getActiveCapability();
  },

  hasBackend(id: string): boolean {
    if (id === "mock-backend") return true;
    const row = db.select().from(modelEndpoints).where(eq(modelEndpoints.id, id)).all()[0];
    return Boolean(row && parsePurpose(row.purpose) === "chat");
  },

  getBackends(): ModelBackend[] {
    const list: ModelBackend[] = [new MockBackend()];
    const rows = db.select().from(modelEndpoints).all();
    for (const r of rows) {
      if (r.provider === "mock" || r.endpoint === "local") {
        list.push(new MockBackend());
        continue;
      }
      list.push(
        new OpenAICompatibleBackend(
          r.id,
          r.name,
          r.endpoint,
          r.apiKey,
          r.modelId,
          (r.provider as ModelProvider) || "openai_compatible"
        )
      );
    }
    return list;
  },

  getBackendMetadataList() {
    const list: any[] = [
      {
        id: "mock-backend",
        name: t("model.mock"),
        type: "mock",
        provider: "mock",
        purpose: "chat",
        endpoint: "local",
        modelId: "mock",
        isActive: 0,
        supports_thinking: true,
        supports_disable_thinking: true,
        thinking_control: "none",
        default_thinking: "auto"
      }
    ];

    const rows = db.select().from(modelEndpoints).all();
    for (const r of rows) {
      const cap = rowToCapability(r);
      const purpose = parsePurpose(r.purpose);
      list.push({
        id: r.id,
        name: r.name,
        type: "openai-compatible",
        provider: cap.provider,
        purpose,
        endpoint: r.endpoint,
        modelId: r.modelId,
        isActive: r.isActive,
        parameter_schema: parameterSchema(r, cap),
        parameters: cap.parameters,
        supports_thinking: cap.supportsThinking,
        supports_disable_thinking: cap.supportsDisableThinking,
        thinking_control: cap.thinkingControl,
        thinking_off_value: cap.thinkingOffValue ?? null,
        default_thinking: cap.defaultThinking
      });
    }

    const activeChatRow = rows.find(
      (r) => parsePurpose(r.purpose) === "chat" && r.isActive === 1
    );
    if (!activeChatRow) {
      list[0].isActive = 1;
    }

    return list;
  },

  getActiveBackend(): ModelBackend {
    const rows = db
      .select()
      .from(modelEndpoints)
      .where(and(eq(modelEndpoints.isActive, 1), eq(modelEndpoints.purpose, "chat")))
      .all();
    if (rows.length === 0) {
      return new MockBackend();
    }
    const r = rows[0]!;
    if (r.provider === "mock" || r.endpoint === "local") {
      return new MockBackend();
    }
    return new OpenAICompatibleBackend(
      r.id,
      r.name,
      r.endpoint,
      r.apiKey,
      r.modelId,
      (r.provider as ModelProvider) || "openai_compatible"
    );
  },

  getActiveCapability(): ModelCapability {
    const rows = db
      .select()
      .from(modelEndpoints)
      .where(and(eq(modelEndpoints.isActive, 1), eq(modelEndpoints.purpose, "chat")))
      .all();
    if (rows.length === 0) {
      return mergeCapability({ provider: "mock" });
    }
    return rowToCapability(rows[0]!);
  },

  getImageEndpoint(id?: string): (ImageEndpointConfig & { purpose: ModelPurpose }) | null {
    const row = id
      ? db
          .select()
          .from(modelEndpoints)
          .where(and(eq(modelEndpoints.id, id), eq(modelEndpoints.purpose, "image_generation")))
          .all()[0]
      : db
          .select()
          .from(modelEndpoints)
          .where(
            and(eq(modelEndpoints.isActive, 1), eq(modelEndpoints.purpose, "image_generation"))
          )
          .all()[0];
    if (!row) return null;
    return {
      id: row.id,
      name: row.name,
      provider: row.provider,
      endpoint: row.endpoint,
      apiKey: row.apiKey,
      modelId: row.modelId,
      parameters: storedParameters(row),
      purpose: parsePurpose(row.purpose)
    };
  },

  getActiveImageEndpoint(): (ImageEndpointConfig & { purpose: ModelPurpose }) | null {
    return this.getImageEndpoint();
  },

  async testEndpoint(input: ModelTestInput) {
    let apiKey = input.apiKey;
    if ((!apiKey || !apiKey.trim()) && input.existingId) {
      const rows = db
        .select()
        .from(modelEndpoints)
        .where(eq(modelEndpoints.id, input.existingId))
        .all();
      if (rows[0]) apiKey = rows[0].apiKey;
    }
    return runModelTest({ ...input, apiKey });
  },

  addEndpoint(input: {
    parameters?: unknown;
    name: string;
    endpoint: string;
    apiKey: string;
    modelId: string;
    provider?: string;
    purpose?: string;
    probeId?: string;
    capability?: Partial<ModelCapability>;
  }): { ok: true; id: string } | { ok: false; code: string; message: string } {
    const provider = parseProvider(input.provider);
    const purpose = parsePurpose(input.purpose);
    const probe = validateProbeForAdd({
      probeId: input.probeId,
      provider,
      purpose,
      endpoint: input.endpoint,
      apiKey: input.apiKey,
      modelId: input.modelId
    });
    if (!probe.ok) {
      return { ok: false, code: probe.code, message: probe.message };
    }

    const cap = mergeCapability({
      ...probe.capability,
      defaultThinking: input.capability?.defaultThinking ?? probe.capability.defaultThinking,
      provider
    });

    const params = endpointParameters({ ...input, purpose, provider }, cap, input.parameters);
    if (!params.ok) return params;
    const id = `model_${Math.random().toString(36).substring(2, 9)}`;
    db.update(modelEndpoints).set({ isActive: 0 }).where(eq(modelEndpoints.purpose, purpose)).run();

    db.insert(modelEndpoints)
      .values({
        id,
        name: input.name,
        endpoint: input.endpoint,
        apiKey: input.apiKey,
        modelId: input.modelId,
        purpose,
        isActive: 1,
        createdAt: Date.now(),
        parametersJson: params.json,
        provider: cap.provider,
        supportsThinking: cap.supportsThinking ? 1 : 0,
        supportsDisableThinking: cap.supportsDisableThinking ? 1 : 0,
        thinkingControl: cap.thinkingControl,
        thinkingOffValue: cap.thinkingOffValue ?? null,
        defaultThinking: cap.defaultThinking
      })
      .run();
    return { ok: true, id };
  },

  updateEndpoint(input: {
    parameters?: unknown;
    id: string;
    name: string;
    endpoint: string;
    apiKey: string;
    modelId: string;
    provider?: string;
    purpose?: string;
    probeId?: string;
    capability?: Partial<ModelCapability>;
    activate?: boolean;
  }): { ok: true; id: string } | { ok: false; code: string; message: string } {
    const existing = db
      .select()
      .from(modelEndpoints)
      .where(eq(modelEndpoints.id, input.id))
      .all()[0];
    if (!existing) {
      return { ok: false, code: "NOT_FOUND", message: t("host.modelMissing", input.id) };
    }
    const apiKey = input.apiKey?.trim() ? input.apiKey : existing.apiKey;
    const provider = parseProvider(input.provider ?? existing.provider);
    const purpose = parsePurpose(input.purpose ?? existing.purpose);
    const probe = validateProbeForAdd({
      probeId: input.probeId,
      provider,
      purpose,
      endpoint: input.endpoint,
      apiKey,
      modelId: input.modelId
    });
    if (!probe.ok) {
      return { ok: false, code: probe.code, message: probe.message };
    }
    const cap = mergeCapability({
      ...probe.capability,
      defaultThinking: input.capability?.defaultThinking ?? probe.capability.defaultThinking,
      provider
    });
    const unchangedModel = existing.modelId === input.modelId && existing.provider === provider &&
      existing.purpose === purpose && existing.endpoint === input.endpoint;
    const params = endpointParameters({ ...input, purpose, provider }, cap,
      input.parameters === undefined && unchangedModel ? storedParameters(existing, cap) : input.parameters);
    if (!params.ok) return params;
    const makeActive = existing.isActive === 1 || input.activate === true;
    if (makeActive) {
      db.update(modelEndpoints).set({ isActive: 0 }).where(eq(modelEndpoints.purpose, purpose)).run();
    }
    db.update(modelEndpoints)
      .set({
        name: input.name,
        endpoint: input.endpoint,
        apiKey,
        modelId: input.modelId,
        purpose,
        provider: cap.provider,
        supportsThinking: cap.supportsThinking ? 1 : 0,
        supportsDisableThinking: cap.supportsDisableThinking ? 1 : 0,
        thinkingControl: cap.thinkingControl,
        thinkingOffValue: cap.thinkingOffValue ?? null,
        defaultThinking: cap.defaultThinking,
        parametersJson: params.json,
        isActive: makeActive ? 1 : existing.isActive
      })
      .where(eq(modelEndpoints.id, input.id))
      .run();
    return { ok: true, id: input.id };
  },

  activateEndpoint(id: string) {
    if (id === "mock-backend") {
      db.update(modelEndpoints).set({ isActive: 0 }).where(eq(modelEndpoints.purpose, "chat")).run();
      return;
    }
    const target = db.select().from(modelEndpoints).where(eq(modelEndpoints.id, id)).all()[0];
    if (!target) return;
    const purpose = parsePurpose(target.purpose);
    db.update(modelEndpoints).set({ isActive: 0 }).where(eq(modelEndpoints.purpose, purpose)).run();
    db.update(modelEndpoints).set({ isActive: 1 }).where(eq(modelEndpoints.id, id)).run();
  },

  deleteEndpoint(id: string) {
    db.delete(modelEndpoints).where(eq(modelEndpoints.id, id)).run();
  },

  getContextWindow(id?: string): number {
    const DEFAULT_WINDOW = 32768;
    if (!id || id === "mock-backend") return DEFAULT_WINDOW;
    const row = db.select().from(modelEndpoints).where(eq(modelEndpoints.id, id)).all()[0];
    if (row?.contextWindow && row.contextWindow > 0) return row.contextWindow;
    const model = (row?.modelId ?? "").toLowerCase();
    if (model.includes("gemini-2") || model.includes("gemini-1.5")) return 128000;
    if (model.includes("claude")) return 128000;
    if (model.includes("gpt-4o") || model.includes("gpt-4.1") || model.includes("deepseek")) {
      return 64000;
    }
    return DEFAULT_WINDOW;
  },

  isCloudBackend(backend: ModelBackend): boolean {
    if (backend.type === "mock") return false;
    return true;
  },

  validatePrivacyPolicy(backend: ModelBackend, privacyMode: string): boolean {
    if (privacyMode === "local_only") {
      if (backend.type === "openai-compatible") {
        return false;
      }
    }
    return true;
  }
};
