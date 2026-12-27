/**
 * Phase 11 security boundary: envelope keys, kill switch, redaction,
 * allow/deny lists, injection hints, and audit export.
 */
export {
  generateEd25519KeyPair,
  generateX25519KeyPair,
  x25519KeyPairFromSeed,
  x25519SharedSecret,
  signEd25519,
  verifyEd25519,
  deriveEnvelopeKey,
  deriveEnvelopeKeyFromShared,
  encryptAesGcm,
  decryptAesGcm
} from "./keys";
export {
  engageKillSwitch,
  resumeKillSwitch,
  getKillSwitchState,
  isKillSwitchEngaged,
  getKillAbortSignal,
  resetKillSwitch,
  type KillSwitchState
} from "./kill";
export { redactText, redactValue } from "./redact";
export {
  getSecurityPolicy,
  setSecurityPolicy,
  resetSecurityPolicy,
  isToolDenied,
  type SecurityPolicy
} from "./policy";
export { detectInjection, type InjectionHint } from "./injection";
export { exportAudit, type AuditExportQuery } from "./audit_export";
export { handleSecurityCommand, type SecurityCommandDeps } from "./commands";
export { resetSecurityState } from "./reset";
