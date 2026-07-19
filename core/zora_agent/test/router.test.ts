import { expect, test, describe, beforeAll, afterAll } from "bun:test";
import { initDatabase } from "../src/database/db";
import { modelRouter } from "../src/models/router";
import { MockBackend } from "../src/models/mock";
import { OpenAICompatibleBackend } from "../src/models/openai";

describe("Model Router and Privacy Policies", () => {
  beforeAll(() => {
    initDatabase();
  });

  test("Model Router DB management (add requires probe, activate, list, delete)", async () => {
    const initialList = modelRouter.getBackends();
    expect(initialList.length).toBeGreaterThanOrEqual(1);
    expect(initialList[0]!.type).toBe("mock");

    // Probe mock provider (local, no network)
    const probe = await modelRouter.testEndpoint({
      name: "Test Mock Via Probe",
      provider: "mock",
      endpoint: "local",
      apiKey: "",
      modelId: "mock"
    });
    expect((probe.payload as { ok?: boolean }).ok).toBe(true);
    const probeId = (probe.payload as { probe_id?: string }).probe_id!;

    // Add without probe fails
    const noProbe = modelRouter.addEndpoint({
      name: "x",
      endpoint: "local",
      apiKey: "",
      modelId: "mock",
      provider: "mock"
    });
    expect(noProbe.ok).toBe(false);

    const added = modelRouter.addEndpoint({
      name: "Test Mock Stored",
      endpoint: "local",
      apiKey: "",
      modelId: "mock",
      provider: "mock",
      probeId
    });
    expect(added.ok).toBe(true);
    if (!added.ok) return;
    const newId = added.id;

    const meta = modelRouter.getBackendMetadataList().find((m: { id: string }) => m.id === newId);
    expect(meta).toBeDefined();
    expect(meta.provider).toBe("mock");

    modelRouter.activateEndpoint("mock-backend");
    expect(modelRouter.getActiveBackend().type).toBe("mock");

    modelRouter.deleteEndpoint(newId);
    expect(
      modelRouter.getBackendMetadataList().some((m: { id: string }) => m.id === newId)
    ).toBe(false);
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
