import { translate, type MessageArgs, type MessageKey } from "../../../i18n/runtime/catalog";
import { currentLocale } from "./scope";

/** Resolve the active request language at the point of presentation. */
export function t<K extends MessageKey>(id: K, ...args: MessageArgs<K>): string {
  return translate(currentLocale(), id, ...args);
}
