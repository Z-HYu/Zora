import { expect, test } from "bun:test";
import { getHealthStatus } from "../src";
import { RUNTIME_CAPABILITIES } from "../src/events/protocol";

test("reports Bun agent runtime health", () => {
  const health = getHealthStatus();
  expect(health).toMatchObject({
    ok: true,
    name: "@zora/agent",
    version: "0.1.0",
    runtime: "bun",
    capabilities: RUNTIME_CAPABILITIES
  });
  expect(health.pid).toBe(process.pid);
  expect(typeof health.port).toBe("number");
  expect(typeof health.hostname).toBe("string");
});
