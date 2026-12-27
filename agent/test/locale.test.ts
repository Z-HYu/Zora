import { expect, test } from "bun:test";
import { AgentRunner } from "../src/agent/runner";
import { runStore } from "../src/agent/run/store";
import { runRepository } from "../src/database/repository";
import { abortableSleep } from "../src/models/image/utils";
import { EventBus } from "../src/events/bus";
import { currentLocale, normalizeLocale, t, withLocale } from "../src/i18n/locale";

test("regional tags select only known catalogs, isolated across concurrent callbacks", async () => {
  expect(normalizeLocale("en_GB")).toBe("en");
  expect(normalizeLocale("ZH-Hans")).toBe("zh");
  expect(normalizeLocale("unknown")).toBe("zh");
  const initial = currentLocale();
  const rendered = await Promise.all((["zh", "en"] as const).map(locale => withLocale(locale, async () => {
    await Bun.sleep(1);
    return t("host.newChat");
  })));
  expect(rendered).toEqual(["新对话", "New chat"]);
  expect(currentLocale()).toBe(initial);
});

test("a restored approval continues in the originating run's locale", async () => {
  const runner = new AgentRunner({ events: new EventBus() });
  const state = withLocale("en", () => runner.createRun({
    input: [{ type: "text", text: "run echo localized-approval" }],
    privacyMode: "local_only"
  }));
  await withLocale("zh", () => runner.startRun(state.id));
  expect(state.status).toBe("waiting_for_approval");
  expect(runRepository.getRun(state.id)?.locale).toBe("en");
  runStore.delete(state.id);
  const restored = runStore.hydrateFromDb(state.id)!;
  expect(restored.locale).toBe("en");
  await withLocale("zh", () => runner.resolveApproval(restored.pendingApprovalId!, "denied"));
  expect(restored.status).toBe("completed");
  expect(restored.messages.find(m => m.role === "tool")?.content).toContain("User denied execution permission.");
  runner.deleteThread(state.threadId);
});

test("the cancelling client cannot change the active image request's language", async () => {
  const controller = new AbortController();
  const pending = withLocale("zh", () => abortableSleep(5000, controller.signal));
  withLocale("en", () => controller.abort());
  await expect(pending).rejects.toThrow("图片生成已中止");
});
