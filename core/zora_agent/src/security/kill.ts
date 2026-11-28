import fs from "fs";
import path from "path";
import { getIdentityDir } from "../devices/identity";

export interface KillSwitchState {
  engaged: boolean;
  engagedAt?: number;
  reason?: string;
}

let abort = new AbortController();
let hydrated = false;

function killPath(): string {
  return path.join(getIdentityDir(), "kill-switch.json");
}

function readFile(): KillSwitchState {
  try {
    const file = killPath();
    if (fs.existsSync(file)) {
      const parsed = JSON.parse(fs.readFileSync(file, "utf8")) as KillSwitchState;
      if (typeof parsed.engaged === "boolean") return parsed;
    }
  } catch {
    // default below
  }
  return { engaged: false };
}

function writeFile(state: KillSwitchState): void {
  const file = killPath();
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, JSON.stringify(state, null, 2), "utf8");
}

function hydrate(): KillSwitchState {
  const state = readFile();
  if (!hydrated) {
    hydrated = true;
    if (state.engaged && !abort.signal.aborted) {
      abort.abort();
    }
  }
  return state;
}

export function resetKillSwitch(): void {
  hydrated = false;
  abort = new AbortController();
}

export function getKillSwitchState(): KillSwitchState {
  return hydrate();
}

export function isKillSwitchEngaged(): boolean {
  return hydrate().engaged === true;
}

export function getKillAbortSignal(): AbortSignal {
  hydrate();
  return abort.signal;
}

export function engageKillSwitch(reason?: string): KillSwitchState {
  const state: KillSwitchState = {
    engaged: true,
    engagedAt: Date.now(),
    reason: reason?.trim() || "user"
  };
  writeFile(state);
  hydrated = true;
  if (!abort.signal.aborted) abort.abort();
  return state;
}

export function resumeKillSwitch(): KillSwitchState {
  const state: KillSwitchState = { engaged: false };
  writeFile(state);
  hydrated = true;
  abort = new AbortController();
  return state;
}
