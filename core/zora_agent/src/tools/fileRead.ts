import { throwIfAborted, type Tool } from "./types";
import fs from "fs";
import { resolveWorkspacePath } from "../host";

export class FileReadTool implements Tool {
  name = "file.read";
  description = "Read the contents of a local file within the workspace.";
  risk = "low" as const;
  inputSchema = {
    type: "object",
    properties: {
      path: {
        type: "string",
        description: "The relative path to the file from the workspace root."
      }
    },
    required: ["path"]
  };

  async execute(
    input: { path: string },
    signal?: AbortSignal
  ): Promise<{ content: string }> {
    throwIfAborted(signal);
    const targetPath = resolveWorkspacePath(input.path);

    if (!fs.existsSync(targetPath)) {
      throw new Error(`File not found: ${input.path}`);
    }

    const file = Bun.file(targetPath);
    const content = await file.text();
    return { content };
  }
}
