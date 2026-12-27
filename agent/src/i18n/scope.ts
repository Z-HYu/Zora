import { AsyncLocalStorage } from "node:async_hooks";

import type { Locale } from "../../../i18n/runtime/catalog";

export type { Locale };
const locales = new AsyncLocalStorage<Locale>();

/** Accept regional tags and preserve the Chinese default for legacy clients. */
export function normalizeLocale(tag?: string | null): Locale {
  return tag?.trim().split(/[-_]/, 1)[0]?.toLowerCase() === "en" ? "en" : "zh";
}

/** Language of the current command or run, isolated from concurrent requests. */
export function currentLocale(): Locale {
  return locales.getStore() ?? normalizeLocale(process.env["ZORA_LOCALE"]);
}

/** Scope both synchronous rendering and asynchronous continuations to one language. */
export function withLocale<T>(locale: Locale, action: () => T): T {
  return locales.run(locale, action);
}
