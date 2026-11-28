import { throwIfAborted, type Tool } from "./types";
import fs from "fs";
import path from "path";
import { resolveWorkspacePath } from "../host";

export class FileWriteTool implements Tool {
  name = "file.write";
  description =
    "Create or overwrite a local file with specific text content inside the workspace.";
  risk = "medium" as const;
  inputSchema = {
    type: "object",
    properties: {
      path: {
        type: "string",
        description: "The relative path to the file from the workspace root."
      },
      content: {
        type: "string",
        description: "The text content to write into the file."
      }
    },
    required: ["path", "content"]
  };

  async execute(
    input: {
      path: string;
      content: string;
    },
    signal?: AbortSignal
  ): Promise<{ success: true; path: string }> {
    throwIfAborted(signal);
    const targetPath = resolveWorkspacePath(input.path);

    const parentDir = path.dirname(targetPath);
    if (!fs.existsSync(parentDir)) {
      fs.mkdirSync(parentDir, { recursive: true });
    }

    throwIfAborted(signal);
    await Bun.write(targetPath, input.content);
    return { success: true, path: input.path };
  }
}
