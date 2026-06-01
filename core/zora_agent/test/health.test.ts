import { expect, test } from "bun:test";
import { getHealthStatus } from "../src";

test("reports Bun agent runtime health", () => {
  expect(getHealthStatus()).toEqual({
    ok: true,
    name: "@zora/agent",
    version: "0.1.0",
    runtime: "bun"
  });
});
