import { t } from "./messages";

export { currentLocale, normalizeLocale, withLocale, type Locale } from "./scope";
export { t };

/** Describe a rejection for display while retaining its original wire code. */
export function commandErrorMessage(code: string): string {
  switch (code) {
    case "THREAD_BUSY": return t("host.threadBusy");
    case "THREAD_DELETED": return t("host.threadDeleted");
    case "RUN_ALREADY_EXISTS": return t("host.duplicateRun");
    case "local_admin_required": return t("host.localAdmin");
    case "use_device_command": return t("host.remote");
    case "not_authenticated": return t("host.notAuthenticated");
    case "not_paired": return t("host.pairRequired");
    case "target_device_mismatch": return t("host.target");
    case "envelope_expired": return t("host.expired");
    case "bad_signature":
    case "missing_client_key":
    case "missing_ecdh_key":
    case "decrypt_failed": return t("host.verify");
    case "unsupported_intent":
    case "v2_required": return t("host.unsupported");
    case "invalid_run_id": return t("host.runId");
    case "invalid_thread_id": return t("host.threadId");
    default: return t("host.invalidCommand");
  }
}
