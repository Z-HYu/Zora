/**
 * Host module: facts about the machine this Agent Runtime is running on.
 *
 * - paths: OS app-data / log / cache
 * - workspace: sandboxed file root
 * - shell: platform argv for shell.run
 * - listen: loopback-vs-LAN bind
 * - lock: agent.lock so Flutter can reuse a live process
 *
 * Tools and the WS server import from here. Do not put agent loop,
 * policy, or skill matching in this folder.
 */

export {
  DEFAULT_USER_ID,
  getAppPaths,
  getLegacyAppPaths,
  getZoraHome,
  getZoraUserId,
  migrateLegacyZoraData,
  zoraPaths,
  type AppPaths,
  type LegacyAppPaths
} from "./paths";
export {
  getWorkspaceRoot,
  setWorkspaceRoot,
  ensureWorkspaceRoot,
  resolveWorkspacePath
} from "./workspace";
export { planShellCommand, type ShellInvocation } from "./shell";
export {
  getListenHostname,
  getListenPort,
  advertisedHostname,
  advertisedAgentUrl,
  DEFAULT_AGENT_PORT
} from "./listen";
export {
  normalizeRemoteAddress,
  isLoopbackAddress,
  isHostLocalAddress,
  hostLocalAddresses,
  remoteAddressOf,
  setHostLocalAddressesForTest
} from "./address";
export {
  lockFilePath,
  lockUrl,
  isPidAlive,
  readAgentLock,
  writeAgentLock,
  removeAgentLockIfOwner,
  assertLockAvailable,
  currentLock,
  type AgentLock
} from "./lock";
export {
  FileLogger,
  createLogger,
  logger,
  type LogLevel,
  type LoggerOptions
} from "./logger";
