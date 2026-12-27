import { expect, test } from "bun:test";
import { translate, type MessageArgs, type MessageKey } from "./catalog";
import { keys } from "./keys.generated";

test("the Runtime reads the shared Flutter keys without interpreting inserted strings", () => {
  expect(keys["host.newChat"][0]).toBe("appNewChat");
  expect(translate("en", "host.newChat")).toBe("New chat");
  expect(translate("zh", "host.newChat")).toBe("新对话");
  expect(translate("zh", "host.modelMissing", "{id} $&")).toBe(
    "找不到模型 {id} $&",
  );
  expect(translate("en", "model.effort")).toBe("Reasoning effort");
  expect(translate("en", "replay.missing", 2, 5)).toBe(
    "Missing sequence 2 before 5",
  );
});

test("every Runtime template renders all its parameters in both languages", () => {
  for (const id of Object.keys(keys) as MessageKey[]) {
    const [, parameters] = keys[id];
    const args = parameters.map(([, type], index) =>
      type === "num" ? 19001 + index : `value_${index}`,
    ) as MessageArgs<MessageKey>;
    for (const locale of ["en", "zh"] as const) {
      const message = translate(locale, id, ...args);
      expect(message.trim()).not.toBe("");
      expect(message).not.toMatch(/[{}]/);
      for (const value of args) expect(message).toContain(String(value));
    }
  }
});
