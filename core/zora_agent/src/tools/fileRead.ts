import { Tool } from "./types";
import path from "path";
import fs from "fs";

export class FileReadTool implements Tool {
  name = "file.read";
  description = "Read the contents of a local file within the workspace.";
  risk = "low" as const;
  inputSchema = {
    type: "object",
    properties: {
      path: { type: "string", description: "The relative path to the file from the workspace root." }
    },
    required: ["path"]
  };

  async execute(input: { path: string }): Promise<any> {
    const workspaceRoot = "/Users/a1111/workspace/Zora";
    
    // Resolve absolute path
    const targetPath = path.resolve(workspaceRoot, input.path);
    
    // Safety check: Ensure the path is inside the workspace
    const relative = path.relative(workspaceRoot, targetPath);
    if (relative.startsWith("..") || path.isAbsolute(relative)) {
      throw new Error(`Security Violation: Path "${input.path}" is outside of workspace boundaries.`);
    }

    if (!fs.existsSync(targetPath)) {
      throw new Error(`File not found: ${input.path}`);
    }

    const file = Bun.file(targetPath);
    const content = await file.text();
    return { content };
  }
}
