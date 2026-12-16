import db from "../database/db";
import { modelEndpoints } from "../database/schema";
import { eq } from "drizzle-orm";
import { MockBackend } from "./mock";
import { OpenAICompatibleBackend } from "./openai";
import type { ModelBackend } from "./types";
import {
  capabilityFromRow,
  mergeCapability,
  parseProvider,
  type ModelCapability,
  type ModelProvider
} from "./capability";
import { runModelTest, validateProbeForAdd, type ModelTestInput } from "./probe";

export type { ModelBackend };

function rowToCapability(r: typeof modelEndpoints.$inferSelect): ModelCapability {
  return capabilityFromRow({
    provider: r.provider,
    supportsThinking: r.supportsThinking,
    supportsDisableThinking: r.supportsDisableThinking,
    thinkingControl: r.thinkingControl,
    thinkingOffValue: r.thinkingOffValue,
    defaultThinking: r.defaultThinking
  });
}

export const modelRouter = {
  getBackend(id?: string): ModelBackend {
    if (!id) return this.getActiveBackend();
    if (id === "mock-backend") return new MockBackend();
    const row = db.select().from(modelEndpoints).where(eq(modelEndpoints.id, id)).all()[0];
    if (!row) return this.getActiveBackend();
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
    return db.select().from(modelEndpoints).where(eq(modelEndpoints.id, id)).all().length > 0;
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
        name: "Mock Local Model",
        type: "mock",
        provider: "mock",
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
      list.push({
        id: r.id,
        name: r.name,
        type: "openai-compatible",
        provider: cap.provider,
        endpoint: r.endpoint,
        modelId: r.modelId,
        isActive: r.isActive,
        supports_thinking: cap.supportsThinking,
        supports_disable_thinking: cap.supportsDisableThinking,
        thinking_control: cap.thinkingControl,
        thinking_off_value: cap.thinkingOffValue ?? null,
        default_thinking: cap.defaultThinking
      });
    }

    const activeRow = rows.find((r) => r.isActive === 1);
    if (!activeRow) {
      list[0].isActive = 1;
    }

    return list;
  },

  getActiveBackend(): ModelBackend {
    const rows = db
      .select()
      .from(modelEndpoints)
      .where(eq(modelEndpoints.isActive, 1))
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
      .where(eq(modelEndpoints.isActive, 1))
      .all();
    if (rows.length === 0) {
      return mergeCapability({ provider: "mock" });
    }
    return rowToCapability(rows[0]!);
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
    name: string;
    endpoint: string;
    apiKey: string;
    modelId: string;
    provider?: string;
    probeId?: string;
    capability?: Partial<ModelCapability>;
  }): { ok: true; id: string } | { ok: false; code: string; message: string } {
    const provider = parseProvider(input.provider);
    const probe = validateProbeForAdd({
      probeId: input.probeId,
      provider,
      endpoint: input.endpoint,
      apiKey: input.apiKey,
      modelId: input.modelId
    });
    if (!probe.ok) {
      return { ok: false, code: probe.code, message: probe.message };
    }

    const cap = mergeCapability({
      ...probe.capability,
      ...input.capability,
      provider
    });

    const id = `model_${Math.random().toString(36).substring(2, 9)}`;
    db.update(modelEndpoints).set({ isActive: 0 }).run();

    db.insert(modelEndpoints)
      .values({
        id,
        name: input.name,
        endpoint: input.endpoint,
        apiKey: input.apiKey,
        modelId: input.modelId,
        isActive: 1,
        createdAt: Date.now(),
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
    id: string;
    name: string;
    endpoint: string;
    apiKey: string;
    modelId: string;
    provider?: string;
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
      return { ok: false, code: "NOT_FOUND", message: `Model ${input.id} not found` };
    }
    const apiKey = input.apiKey?.trim() ? input.apiKey : existing.apiKey;
    const provider = parseProvider(input.provider ?? existing.provider);
    const probe = validateProbeForAdd({
      probeId: input.probeId,
      provider,
      endpoint: input.endpoint,
      apiKey,
      modelId: input.modelId
    });
    if (!probe.ok) {
      return { ok: false, code: probe.code, message: probe.message };
    }
    const cap = mergeCapability({
      ...probe.capability,
      ...input.capability,
      provider
    });
    const makeActive = existing.isActive === 1 || input.activate === true;
    if (makeActive) {
      db.update(modelEndpoints).set({ isActive: 0 }).run();
    }
    db.update(modelEndpoints)
      .set({
        name: input.name,
        endpoint: input.endpoint,
        apiKey,
        modelId: input.modelId,
        provider: cap.provider,
        supportsThinking: cap.supportsThinking ? 1 : 0,
        supportsDisableThinking: cap.supportsDisableThinking ? 1 : 0,
        thinkingControl: cap.thinkingControl,
        thinkingOffValue: cap.thinkingOffValue ?? null,
        defaultThinking: cap.defaultThinking,
        isActive: makeActive ? 1 : existing.isActive
      })
      .where(eq(modelEndpoints.id, input.id))
      .run();
    return { ok: true, id: input.id };
  },

  activateEndpoint(id: string) {
    if (id === "mock-backend") {
      db.update(modelEndpoints).set({ isActive: 0 }).run();
      return;
    }
    db.update(modelEndpoints).set({ isActive: 0 }).run();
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
