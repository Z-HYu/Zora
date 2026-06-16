import db from "../database/db";
import { modelEndpoints } from "../database/schema";
import { eq } from "drizzle-orm";
import { MockBackend } from "./mock";
import { OpenAICompatibleBackend } from "./openai";
import type { ModelBackend } from "./types";

export const modelRouter = {
  // Get all configured model backends (including local mock)
  getBackends(): ModelBackend[] {
    const list: ModelBackend[] = [new MockBackend()];
    
    const rows = db.select().from(modelEndpoints).all();
    for (const r of rows) {
      list.push(new OpenAICompatibleBackend(r.id, r.name, r.endpoint, r.apiKey, r.modelId));
    }
    
    return list;
  },

  // Get active backend configuration details (for list response UI metadata)
  getBackendMetadataList() {
    const list: any[] = [
      {
        id: "mock-backend",
        name: "Mock Local Model",
        type: "mock",
        endpoint: "local",
        modelId: "mock",
        isActive: 0
      }
    ];

    const rows = db.select().from(modelEndpoints).all();
    for (const r of rows) {
      list.push({
        id: r.id,
        name: r.name,
        type: "openai-compatible",
        endpoint: r.endpoint,
        modelId: r.modelId,
        isActive: r.isActive
      });
    }

    // Determine active
    const activeRow = rows.find(r => r.isActive === 1);
    if (!activeRow) {
      list[0].isActive = 1;
    }

    return list;
  },

  // Get current active model instance
  getActiveBackend(): ModelBackend {
    const rows = db.select().from(modelEndpoints).where(eq(modelEndpoints.isActive, 1)).all();
    if (rows.length === 0) {
      return new MockBackend();
    }
    const r = rows[0];
    return new OpenAICompatibleBackend(r.id, r.name, r.endpoint, r.apiKey, r.modelId);
  },

  // Add a new OpenAI compatible endpoint
  addEndpoint(name: string, endpoint: string, apiKey: string, modelId: string) {
    const id = `model_${Math.random().toString(36).substring(2, 9)}`;
    // Set all other endpoints to inactive
    db.update(modelEndpoints).set({ isActive: 0 }).run();
    
    db.insert(modelEndpoints).values({
      id,
      name,
      endpoint,
      apiKey,
      modelId,
      isActive: 1,
      createdAt: Date.now()
    }).run();
    return id;
  },

  // Activate specific model and deactivate all others
  activateEndpoint(id: string) {
    if (id === "mock-backend") {
      // Set all other endpoints to inactive
      db.update(modelEndpoints).set({ isActive: 0 }).run();
      return;
    }
    
    // First set all to 0
    db.update(modelEndpoints).set({ isActive: 0 }).run();
    // Then set target to 1
    db.update(modelEndpoints).set({ isActive: 1 }).where(eq(modelEndpoints.id, id)).run();
  },

  // Delete specific endpoint configuration
  deleteEndpoint(id: string) {
    db.delete(modelEndpoints).where(eq(modelEndpoints.id, id)).run();
  },

  // Enforces policy rules
  validatePrivacyPolicy(backend: ModelBackend, privacyMode: string): boolean {
    if (privacyMode === "local_only") {
      if (backend.type === "openai-compatible") {
        return false; // Violates local-only boundary
      }
    }
    return true;
  }
};
export type { ModelBackend };
