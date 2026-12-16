import fs from "fs";
import os from "os";
import path from "path";

export const DEFAULT_USER_ID = "default";

export interface AppPaths {
  home: string;
  usersRoot: string;
  userId: string;
  userHome: string;
  data: string;
  state: string;
  skills: string;
  artifacts: string;
  captures: string;
  log: string;
  cache: string;
  workspace: string;
}

export interface LegacyAppPaths {
  data: string;
  log: string;
  cache: string;
}

/**
 * Sanitizes a user identifier for directory isolation under `~/.zora/users/<userId>`.
 * Rejects path traversal / separators and falls back to `DEFAULT_USER_ID` ("default").
 */
export function getZoraUserId(raw?: string): string {
  const candidate = (raw ?? process.env["ZORA_USER"] ?? "").trim();
  if (!candidate) return DEFAULT_USER_ID;
  const sanitized = candidate.replace(/[^a-zA-Z0-9._-]/g, "_");
  if (!sanitized || sanitized === "." || sanitized === ".." || /^\.+$/.test(sanitized)) {
    return DEFAULT_USER_ID;
  }
  return sanitized;
}

/**
 * Resolves the unified single-directory home for Zora (`~/.zora` by default,
 * overridable via `ZORA_HOME`).
 */
export function getZoraHome(appName = "Zora"): string {
  const fromEnv = process.env["ZORA_HOME"]?.trim();
  if (fromEnv) return path.resolve(fromEnv);
  return path.join(os.homedir(), `.${appName.toLowerCase()}`);
}

/**
 * Two-tier single-root application layout:
 * - Shared app startup / node tier under `~/.zora/`: `state/`, `logs/`, `users/`
 * - User-scoped tier under `~/.zora/users/<userId>/`: `data/`, `skills/`, `artifacts/`, `captures/`, `workspace/`
 */
export function getAppPaths(
  appName = "Zora",
  homeOverride?: string,
  userIdOverride?: string
): AppPaths {
  const home = homeOverride ? path.resolve(homeOverride) : getZoraHome(appName);
  const usersRoot = path.join(home, "users");
  const userId = getZoraUserId(userIdOverride);
  const userHome = path.join(usersRoot, userId);
  const captures = path.join(userHome, "captures");

  return {
    home,
    usersRoot,
    userId,
    userHome,
    data: path.join(userHome, "data"),
    state: path.join(home, "state"),
    skills: path.join(userHome, "skills"),
    artifacts: path.join(userHome, "artifacts"),
    captures,
    log: path.join(home, "logs"),
    cache: captures,
    workspace: path.join(userHome, "workspace")
  };
}

/**
 * Legacy OS-split application directories kept strictly for one-way,
 * non-destructive migration into `~/.zora`.
 */
export function getLegacyAppPaths(
  appName = "Zora",
  homedirOverride?: string
): LegacyAppPaths {
  const homedir = homedirOverride ?? os.homedir();
  const platform = os.platform();

  let dataDir: string;
  let logDir: string;
  let cacheDir: string;

  if (platform === "darwin") {
    dataDir = path.join(homedir, "Library", "Application Support", appName);
    logDir = path.join(homedir, "Library", "Logs", appName);
    cacheDir = path.join(homedir, "Library", "Caches", appName);
  } else if (platform === "win32") {
    const localAppData =
      process.env["LOCALAPPDATA"] || path.join(homedir, "AppData", "Local");
    dataDir = path.join(localAppData, appName);
    logDir = path.join(localAppData, appName, "Logs");
    cacheDir = path.join(localAppData, appName, "Cache");
  } else {
    const xdgData =
      process.env["XDG_DATA_HOME"] || path.join(homedir, ".local", "share");
    const xdgCache =
      process.env["XDG_CACHE_HOME"] || path.join(homedir, ".cache");
    dataDir = path.join(xdgData, appName);
    logDir = path.join(xdgData, appName, "logs");
    cacheDir = path.join(xdgCache, appName);
  }

  return {
    data: dataDir,
    log: logDir,
    cache: cacheDir
  };
}

function copyFileIfMissing(
  src: string,
  dest: string,
  migrated: string[]
): boolean {
  try {
    if (!fs.existsSync(src) || fs.existsSync(dest)) return false;
    if (!fs.statSync(src).isFile()) return false;
    fs.mkdirSync(path.dirname(dest), { recursive: true });
    fs.copyFileSync(src, dest);
    if (fs.existsSync(dest)) {
      migrated.push(dest);
      return true;
    }
    return false;
  } catch {
    return false;
  }
}

function mergeDirIfMissing(
  srcDir: string,
  destDir: string,
  migrated: string[]
): void {
  try {
    if (!fs.existsSync(srcDir) || !fs.statSync(srcDir).isDirectory()) return;
    fs.mkdirSync(destDir, { recursive: true });
    for (const entry of fs.readdirSync(srcDir, { withFileTypes: true })) {
      const srcPath = path.join(srcDir, entry.name);
      const destPath = path.join(destDir, entry.name);
      if (entry.isDirectory()) {
        mergeDirIfMissing(srcPath, destPath, migrated);
      } else if (entry.isFile()) {
        copyFileIfMissing(srcPath, destPath, migrated);
      }
    }
  } catch {
    // Non-blocking best-effort migration
  }
}

function removeDirIfEmpty(dir: string): void {
  try {
    if (!fs.existsSync(dir) || !fs.statSync(dir).isDirectory()) return;
    if (fs.readdirSync(dir).length === 0) {
      fs.rmdirSync(dir);
    }
  } catch {
    // ignore
  }
}

/**
 * Relocates files from the previous flat `~/.zora/{data,skills,artifacts,captures,workspace}`
 * layout into `~/.zora/users/default/*`, removing migrated source files & empty flat dirs
 * only after confirming destination existence.
 */
function relocateFlatDir(
  flatDir: string,
  targetDir: string,
  migrated: string[]
): void {
  try {
    if (path.resolve(flatDir) === path.resolve(targetDir)) return;
    if (!fs.existsSync(flatDir) || !fs.statSync(flatDir).isDirectory()) return;

    fs.mkdirSync(targetDir, { recursive: true });
    for (const entry of fs.readdirSync(flatDir, { withFileTypes: true })) {
      const srcPath = path.join(flatDir, entry.name);
      const destPath = path.join(targetDir, entry.name);
      if (entry.isDirectory()) {
        relocateFlatDir(srcPath, destPath, migrated);
      } else if (entry.isFile()) {
        const copied = copyFileIfMissing(srcPath, destPath, migrated);
        if (copied && fs.existsSync(destPath)) {
          try {
            fs.unlinkSync(srcPath);
          } catch {
            // ignore unlink error
          }
        }
      }
    }
    removeDirIfEmpty(flatDir);
  } catch {
    // Non-blocking best-effort migration
  }
}

const LEGACY_STATE_FILES = [
  "device-identity.json",
  "paired-clients.json",
  "command-replay.json",
  "kill-switch.json",
  "security-policy.json"
] as const;

/**
 * Two-tier idempotent migration:
 * 1. App-level (`state/`, `logs/`): non-destructive copy from legacy OS dirs (skips `agent.lock`).
 * 2. User-level (`users/default/*`, only when `targetPaths.userId === DEFAULT_USER_ID`):
 *    first relocates any previous flat `~/.zora/{data,skills,artifacts,captures,workspace}` layout
 *    and cleans up empty top-level folders, then falls back to legacy OS dirs.
 */
export function migrateLegacyZoraData(
  targetPaths: AppPaths = zoraPaths,
  legacyPaths: LegacyAppPaths = getLegacyAppPaths("Zora")
): { migrated: string[] } {
  const migrated: string[] = [];

  if (path.resolve(targetPaths.home) === path.resolve(legacyPaths.data)) {
    return { migrated };
  }

  // 1. App-level state & logs (safe for any active userId)
  for (const stateFile of LEGACY_STATE_FILES) {
    copyFileIfMissing(
      path.join(legacyPaths.data, stateFile),
      path.join(targetPaths.state, stateFile),
      migrated
    );
  }
  mergeDirIfMissing(legacyPaths.log, targetPaths.log, migrated);

  // 2. User-level data/skills/artifacts/captures/workspace (default user only)
  if (targetPaths.userId !== DEFAULT_USER_ID) {
    return { migrated };
  }

  // 2a. Relocate previous flat ~/.zora/{data,skills,artifacts,captures,workspace} -> ~/.zora/users/default/*
  const flatData = path.join(targetPaths.home, "data");
  if (path.resolve(flatData) !== path.resolve(targetPaths.data)) {
    const flatDb = path.join(flatData, "zora.db");
    const targetDb = path.join(targetPaths.data, "zora.db");
    if (fs.existsSync(flatDb) && !fs.existsSync(targetDb)) {
      const dbCopied = copyFileIfMissing(flatDb, targetDb, migrated);
      if (dbCopied && fs.existsSync(targetDb)) {
        copyFileIfMissing(`${flatDb}-wal`, `${targetDb}-wal`, migrated);
        copyFileIfMissing(`${flatDb}-shm`, `${targetDb}-shm`, migrated);
        try {
          fs.unlinkSync(flatDb);
          if (fs.existsSync(`${flatDb}-wal`) && fs.existsSync(`${targetDb}-wal`)) {
            fs.unlinkSync(`${flatDb}-wal`);
          }
          if (fs.existsSync(`${flatDb}-shm`) && fs.existsSync(`${targetDb}-shm`)) {
            fs.unlinkSync(`${flatDb}-shm`);
          }
        } catch {
          // ignore cleanup failure
        }
      }
    }
    removeDirIfEmpty(flatData);
  }

  relocateFlatDir(path.join(targetPaths.home, "skills"), targetPaths.skills, migrated);
  relocateFlatDir(path.join(targetPaths.home, "artifacts"), targetPaths.artifacts, migrated);
  relocateFlatDir(path.join(targetPaths.home, "captures"), targetPaths.captures, migrated);
  relocateFlatDir(path.join(targetPaths.home, "workspace"), targetPaths.workspace, migrated);

  // 2b. Fallback non-destructive copy from legacy OS directories
  const legacyDb = path.join(legacyPaths.data, "zora.db");
  const targetDb = path.join(targetPaths.data, "zora.db");
  if (fs.existsSync(legacyDb) && !fs.existsSync(targetDb)) {
    copyFileIfMissing(legacyDb, targetDb, migrated);
    copyFileIfMissing(`${legacyDb}-wal`, `${targetDb}-wal`, migrated);
    copyFileIfMissing(`${legacyDb}-shm`, `${targetDb}-shm`, migrated);
  }

  mergeDirIfMissing(
    path.join(legacyPaths.data, "skills"),
    targetPaths.skills,
    migrated
  );
  mergeDirIfMissing(
    path.join(legacyPaths.cache, "captures"),
    targetPaths.captures,
    migrated
  );

  return { migrated };
}

export const zoraPaths = getAppPaths("Zora");
