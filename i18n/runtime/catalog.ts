import en from "../arb/app_en.arb" with { type: "json" };
import zh from "../arb/app_zh.arb" with { type: "json" };
import { keys } from "./keys.generated";

const catalogs = { en, zh };
export type Locale = keyof typeof catalogs;
export type MessageKey = keyof typeof keys;

type ParameterValues<T extends readonly (readonly [string, string])[]> = {
  -readonly [Index in keyof T]: T[Index][1] extends "num" ? number : string;
};
export type MessageArgs<K extends MessageKey> = ParameterValues<
  (typeof keys)[K][1]
>;

/** Render one checked ARB template. Never parse inserted user data as message syntax. */
export function translate<K extends MessageKey>(
  locale: Locale,
  id: K,
  ...args: MessageArgs<K>
): string {
  const [resource, parameters] = keys[id];
  const message = catalogs[locale][resource];
  if (typeof message !== "string")
    throw new Error(`Missing i18n resource ${locale}.${resource}`);
  if (!parameters.length) return message;
  return message.replace(/\{(\w+)\}/g, (_, name: string) => {
    const index = parameters.findIndex(([key]) => key === name);
    if (index < 0) throw new Error(`Unknown parameter ${resource}.${name}`);
    return String(args[index]);
  });
}
