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

export const zoraPaths = getAppPaths("Zora");
