import { t } from "../../i18n/locale";
import { auditRepository } from "../../database/repository";
import { modelRouter, validateEndpointPrivacy } from "../../models/router";
import type { RunState } from "../run/state";

/** Resolve the current backend before routing or inference. Audit and reject disallowed access before sending data. */
export function requireModelAccess(state: RunState) {
  const backend = modelRouter.getBackend(state.modelId);
  const privacy = state.privacyMode;
  if (!modelRouter.validatePrivacyPolicy(backend, privacy) ||
      (privacy === "allow_lan" && backend.type !== "mock" && (!("endpoint" in backend) ||
        !validateEndpointPrivacy(String(backend.endpoint), privacy).allowed))) {
    auditRepository.addAuditEvent(state.id, "system", "policy.violation", {
      backend_id: backend.id, backend_name: backend.name, privacy_mode: privacy,
    });
    throw new Error(t("agent.privacy", backend.name, privacy));
  }
  return backend;
}
