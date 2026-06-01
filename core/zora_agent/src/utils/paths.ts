import os from "os";
import path from "path";

export interface AppPaths {
  data: string;
  log: string;
  cache: string;
}

/**
 * Returns OS-specific standard directory paths for the application.
 * Conforms to:
 * - macOS: ~/Library/Application Support/AppName, ~/Library/Logs/AppName
 * - Windows: LocalAppData/AppName, LocalAppData/AppName/Logs
 * - Linux: ~/.local/share/AppName, ~/.local/share/AppName/logs
 */
export function getAppPaths(appName: string): AppPaths {
  const homedir = os.homedir();
  const platform = os.platform();

  let dataDir: string;
  let logDir: string;
  let cacheDir: string;

  if (platform === "darwin") {
    dataDir = path.join(homedir, "Library", "Application Support", appName);
    logDir = path.join(homedir, "Library", "Logs", appName);
    cacheDir = path.join(homedir, "Library", "Caches", appName);
  } else if (platform === "win32") {
    const localAppData = process.env.LOCALAPPDATA || path.join(homedir, "AppData", "Local");
    dataDir = path.join(localAppData, appName);
    logDir = path.join(localAppData, appName, "Logs");
    cacheDir = path.join(localAppData, appName, "Cache");
  } else {
    const xdgData = process.env.XDG_DATA_HOME || path.join(homedir, ".local", "share");
    const xdgCache = process.env.XDG_CACHE_HOME || path.join(homedir, ".cache");
    dataDir = path.join(xdgData, appName);
    logDir = path.join(xdgData, appName, "logs");
    cacheDir = path.join(xdgCache, appName);
  }

  return {
    data: dataDir,
    log: logDir,
    cache: cacheDir,
  };
}

// Global path singleton configuration for Zora
export const zoraPaths = getAppPaths("Zora");
