import { resetKillSwitch } from "./kill";
import { resetSecurityPolicy } from "./policy";

export function resetSecurityState(): void {
  resetKillSwitch();
  resetSecurityPolicy();
}
