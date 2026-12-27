import { t } from "../../i18n/locale";
import flash from "../registry/google/gemini-2.5-flash-image.json";

export const geminiResolutions: Readonly<Record<string, string>> = flash.resolutions;
export const geminiRatios = Object.keys(geminiResolutions);

export function isOfficialGoogleHost(endpoint: string): boolean {
  try {
    return new URL(endpoint).hostname === "generativelanguage.googleapis.com";
  } catch { return false; }
}

export function geminiAspectRatio(ratio?: string, size?: string, allowed = geminiRatios): string | undefined {
  if (ratio !== undefined) {
    if (!allowed.includes(ratio)) {
      throw new Error(t("model.enum", "aspectRatio", allowed.join(t("list.separator"))));
    }
    return ratio;
  }
  if (size === undefined) return undefined;
  const match = /^([1-9]\d{0,5})[x×*]([1-9]\d{0,5})$/i.exec(size.trim());
  if (!match) throw new Error(t("image.dimensions"));
  const target = Number(match[1]) / Number(match[2]);
  // Compare in log space to treat portrait and landscape symmetrically.
  const distance = (label: string) => {
    const [w, h] = label.split(":").map(Number);
    return Math.abs(Math.log(target / (w! / h!)));
  };
  return allowed.reduce((a, b) => distance(a) <= distance(b) ? a : b);
}
