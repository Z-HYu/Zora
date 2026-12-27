import { t } from "../i18n/locale";
import fs from "fs";
import path from "path";
import { zoraPaths } from "./paths";

let overrideRoot: string | null = null;

/**
 * Tests inject a temp directory so file/shell tools never touch the repo or
 * the user's AppData. Pass `null` to restore the process default.
 */
export function setWorkspaceRoot(root: string | null): void {
  overrideRoot = root;
}

function detectMonorepoRoot(): string | undefined {
  // host/workspace.ts → src/host → src → agent → repo root
  const candidate = path.resolve(import.meta.dir, "../../..");
  const flutterApp = path.join(candidate, "client", "pubspec.yaml");
  const agentPkg = path.join(candidate, "agent", "package.json");
  if (fs.existsSync(flutterApp) && fs.existsSync(agentPkg)) {
    return candidate;
  }
  return undefined;
}

function defaultWorkspaceRoot(): string {
  const fromEnv = process.env["ZORA_WORKSPACE"]?.trim();
  if (fromEnv) return path.resolve(fromEnv);

  const repo = detectMonorepoRoot();
  if (repo) return repo;

  return zoraPaths.workspace;
}

export function getWorkspaceRoot(): string {
  if (overrideRoot) return path.resolve(overrideRoot);
  return defaultWorkspaceRoot();
}

export function ensureWorkspaceRoot(): string {
  const root = getWorkspaceRoot();
  fs.mkdirSync(root, { recursive: true });
  return root;
}

function isInsideRoot(root: string, target: string): boolean {
  const rootResolved = path.resolve(root);
  const targetResolved = path.resolve(target);
  const relative = path.relative(rootResolved, targetResolved);
  if (relative === "") return true;
  if (path.isAbsolute(relative)) return false;
  if (relative === "..") return false;
  if (relative.startsWith(`..${path.sep}`)) return false;

  const prefix = rootResolved.endsWith(path.sep)
    ? rootResolved
    : rootResolved + path.sep;
  if (process.platform === "win32") {
    return targetResolved.toLowerCase().startsWith(prefix.toLowerCase());
  }
  return targetResolved.startsWith(prefix);
}

/**
 * Resolve a user-supplied path inside the workspace sandbox.
 * Rejects traversal, absolute paths on another root, and NUL bytes.
 */
export function resolveWorkspacePath(userPath: string): string {
  if (typeof userPath !== "string" || userPath.length === 0) {
    throw new Error(t("workspace.outside", userPath));
  }
  if (userPath.includes("\0")) {
    throw new Error(t("workspace.outside", userPath));
  }

  const root = path.resolve(getWorkspaceRoot());
  const target = path.resolve(root, userPath);
  if (!isInsideRoot(root, target)) {
    throw new Error(t("workspace.outside", userPath));
  }
  return target;
}
