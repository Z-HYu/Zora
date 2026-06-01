import { expect, test, describe, beforeAll, afterAll } from "bun:test";
import { initDatabase } from "../src/database/db";
import { modelRouter } from "../src/models/router";
import { MockBackend } from "../src/models/mock";
import { OpenAICompatibleBackend } from "../src/models/openai";

describe("Model Router and Privacy Policies", () => {
  beforeAll(() => {
    initDatabase();
  });

  test("Model Router DB management (add, activate, list, delete)", () => {
    // 1. Initial list should have at least the default Mock backend
    const initialList = modelRouter.getBackends();
    expect(initialList.length).toBeGreaterThanOrEqual(1);
    expect(initialList[0].type).toBe("mock");

    // 2. Add an OpenAI compatible endpoint
    const name = "Test GPT";
    const endpoint = "https://api.openai.com/v1";
    const apiKey = "sk-test-key";
    const modelId = "gpt-4o";
    const newId = modelRouter.addEndpoint(name, endpoint, apiKey, modelId);
    expect(newId).toBeDefined();

    // 3. Verify it is listed
    const afterAddList = modelRouter.getBackends();
    const inserted = afterAddList.find(b => b.id === newId) as OpenAICompatibleBackend;
    expect(inserted).toBeDefined();
    expect(inserted.name).toBe(name);
    expect(inserted.endpoint).toBe(endpoint);
    expect(inserted.modelId).toBe(modelId);

    // 4. Activate the newly added cloud endpoint
    modelRouter.activateEndpoint(newId);
    const activeBackend = modelRouter.getActiveBackend();
    expect(activeBackend.id).toBe(newId);
    expect(activeBackend.type).toBe("openai-compatible");

    // 5. Delete and fall back
    modelRouter.deleteEndpoint(newId);
    const afterDeleteActive = modelRouter.getActiveBackend();
    expect(afterDeleteActive.type).toBe("mock");
  });

  test("Privacy boundary checks (LocalOnly violation)", () => {
    const mockModel = new MockBackend();
    const cloudModel = new OpenAICompatibleBackend("test-cloud", "Cloud LLM", "https://api.openai.com/v1", "key", "gpt-4");

    // Mock local models should be allowed under local_only
    const localAllowed = modelRouter.validatePrivacyPolicy(mockModel, "local_only");
    expect(localAllowed).toBe(true);

    // Cloud models MUST be blocked under local_only
    const cloudAllowed = modelRouter.validatePrivacyPolicy(cloudModel, "local_only");
    expect(cloudAllowed).toBe(false);

    // Cloud models are allowed under cloud / non-local_only settings
    const cloudAllowedOnCloud = modelRouter.validatePrivacyPolicy(cloudModel, "allow_cloud");
    expect(cloudAllowedOnCloud).toBe(true);
  });

  test("Mock model typewriter stream generator", async () => {
    const mock = new MockBackend();
    const req = {
      model: "mock-backend",
      messages: [{ role: "user" as const, content: "Hello Test" }]
    };

    const generator = mock.generateStream(req);
    const chunks: string[] = [];
    let isDone = false;

    for await (const chunk of generator) {
      if (chunk.text) {
        chunks.push(chunk.text);
      }
      if (chunk.done) {
        isDone = true;
      }
    }

    expect(isDone).toBe(true);
    expect(chunks.length).toBeGreaterThan(0);
    expect(chunks.join("")).toContain("Hello Test");
  });
});
