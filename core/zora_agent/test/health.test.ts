import { expect, test } from "bun:test";
import { getHealthStatus } from "../src";

test("reports Bun agent runtime health", () => {
  const health = getHealthStatus();
  expect(health).toMatchObject({
    ok: true,
    name: "@zora/agent",
    version: "0.1.0",
    runtime: "bun"
  });
  expect(health.pid).toBe(process.pid);
  expect(typeof health.port).toBe("number");
  expect(typeof health.hostname).toBe("string");
});
