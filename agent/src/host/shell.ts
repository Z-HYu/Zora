import os from "os";
import { ensureWorkspaceRoot } from "./workspace";

export interface ShellInvocation {
  argv: string[];
  cwd: string;
}

/**
 * Build a platform-native argv for `command`. cwd is always the workspace.
 * `platform` is injectable so tests can cover Windows without running there.
 */
export function planShellCommand(
  command: string,
  platform: NodeJS.Platform = os.platform()
): ShellInvocation {
  const cwd = ensureWorkspaceRoot();

  if (platform === "win32") {
    return {
      argv: [
        "powershell.exe",
        "-NoProfile",
        "-NonInteractive",
        "-Command",
        command
      ],
      cwd
    };
  }

  if (platform === "darwin") {
    const shell =
      process.env["SHELL"] && process.env["SHELL"].length > 0
        ? process.env["SHELL"]
        : "/bin/zsh";
    return { argv: [shell, "-c", command], cwd };
  }

  return { argv: ["/bin/bash", "-c", command], cwd };
}
