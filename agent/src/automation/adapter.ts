import { LinuxAutomationAdapter } from "./linux";
import { MacosAutomationAdapter } from "./macos";
import { WindowsAutomationAdapter } from "./windows";
import type { AutomationAdapter } from "./types";

let override: AutomationAdapter | null = null;

export function createAutomationAdapter(
  platform = process.platform
): AutomationAdapter {
  if (platform === "darwin") return new MacosAutomationAdapter();
  if (platform === "win32") return new WindowsAutomationAdapter();
  return new LinuxAutomationAdapter();
}

export function getAutomationAdapter(): AutomationAdapter {
  return override ?? createAutomationAdapter();
}

/** Tests inject a fake capture so CI does not need a display. */
export function setAutomationAdapter(adapter: AutomationAdapter | null): void {
  override = adapter;
}
