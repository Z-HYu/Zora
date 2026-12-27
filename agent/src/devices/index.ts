/**
 * Device identity, pairing, CommandEnvelope, and Control presence.
 * Relay stays in-process: the Agent WebSocket is the local development relay.
 * Envelope v2 seals with Ed25519 + AES-GCM over an X25519 shared secret.
 * HMAC v1 remains accepted for clients without signing/ECDH keys.
 */
export { loadOrCreateIdentity, setIdentityDir, getIdentityDir } from "./identity";
export {
  startPairing,
  pairClient,
  resetPairingState,
  findClientByToken,
  findClientById,
  listPairedClients,
  revokeClient
} from "./pairing";
export {
  signEnvelope,
  sealEnvelope,
  openEnvelope,
  verifyEnvelope,
  parseEnvelope,
  canonicalizeEnvelope,
  canonicalizeEnvelopeV2,
  relayView,
  type CommandEnvelope
} from "./envelope";
export {
  noteSocketOpen,
  noteSocketClose,
  identifySocket,
  listDevices,
  resetPresence,
  isAuthorizedSubscriber,
  forEachAuthorizedSocket,
  forgetClientSockets,
  closeSockets
} from "./presence";
export {
  authorizeWsCommand,
  isLocalAdmin,
  isPairedControl
} from "./access";
export { handleDeviceCommand, type DeviceCommandDeps } from "./commands";
export { recallCommand, rememberCommand, resetReplayState } from "./replay";
