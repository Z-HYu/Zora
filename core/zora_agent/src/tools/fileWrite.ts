import { Tool } from "./types";
import path from "path";
import fs from "fs";

export class FileWriteTool implements Tool {
  name = "file.write";
  description = "Create or overwrite a local file with specific text content inside the workspace.";
  risk = "medium" as const;
  inputSchema = {
    type: "object",
    properties: {
      path: { type: "string", description: "The relative path to the file from the workspace root." },
      content: { type: "string", description: "The text content to write into the file." }
    },
    required: ["path", "content"]
  };

  async execute(input: { path: string; content: string }): Promise<any> {
    const workspaceRoot = "/Users/a1111/workspace/Zora";
    
    // Resolve absolute path
    const targetPath = path.resolve(workspaceRoot, input.path);
    
    // Safety check: Ensure the path is inside the workspace
    const relative = path.relative(workspaceRoot, targetPath);
    if (relative.startsWith("..") || path.isAbsolute(relative)) {
      throw new Error(`Security Violation: Path "${input.path}" is outside of workspace boundaries.`);
    }

    // Ensure parent directory exists
    const parentDir = path.dirname(targetPath);
    if (!fs.existsSync(parentDir)) {
      fs.mkdirSync(parentDir, { recursive: true });
    }

    await Bun.write(targetPath, input.content);
    return { success: true, path: input.path };
  }
}
