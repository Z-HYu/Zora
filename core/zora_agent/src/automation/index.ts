/**
 * Desktop automation adapters. Tools import from here.
 * Click / type are intentionally absent until they go through approval UX.
 */
export {
  UnsupportedAutomationError,
  type AutomationAdapter,
  type ScreenCaptureInput,
  type ScreenCaptureResult
} from "./types";
export {
  createAutomationAdapter,
  getAutomationAdapter,
  setAutomationAdapter
} from "./adapter";
export { MacosAutomationAdapter } from "./macos";
export { WindowsAutomationAdapter } from "./windows";
export { LinuxAutomationAdapter } from "./linux";
