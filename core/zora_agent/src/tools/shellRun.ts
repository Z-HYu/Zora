import { Tool } from "./types";

export class ShellRunTool implements Tool {
  name = "shell.run";
  description = "Execute a local shell command on the host operating system.";
  risk = "high" as const;
  inputSchema = {
    type: "object",
    properties: {
      command: { type: "string", description: "The exact shell command line string to run." }
    },
    required: ["command"]
  };

  async execute(input: { command: string }): Promise<any> {
    const workspaceRoot = "/Users/a1111/workspace/Zora";
    
    // Use Bun's native subprocess spawning API
    const proc = Bun.spawn({
      cmd: ["zsh", "-c", input.command],
      cwd: workspaceRoot,
      stdout: "pipe",
      stderr: "pipe"
    });

    const stdoutText = await new Response(proc.stdout).text();
    const stderrText = await new Response(proc.stderr).text();
    
    // Wait for exit code
    const exitCode = await proc.exited;

    return {
      exitCode,
      stdout: stdoutText,
      stderr: stderrText
    };
  }
}
