import { t } from "../i18n/locale";

function detail(error: unknown): string {
  if (error instanceof Error && error.message) return error.message;
  if (typeof error === "string" && error) return error;
  return t("error.unknown");
}

/** Keep provider diagnostics intact while explaining native transport failures to the caller. */
export async function fetchModel(url: string, options: RequestInit): Promise<Response> {
  try {
    return await fetch(url, options);
  } catch (error) {
    // The initiating operation knows whether its deadline or the user cancelled the request.
    if (options.signal?.aborted) throw error;
    throw new Error(t("model.connectionError", detail(error)), { cause: error });
  }
}

/** Read the provider's body once. Callers validate the provider-specific payload shape. */
export async function readModelJson(response: Response): Promise<unknown> {
  try {
    return await response.json();
  } catch (error) {
    if (error instanceof SyntaxError) {
      throw new Error(t("model.invalidResponse", detail(error)), { cause: error });
    }
    throw error;
  }
}
