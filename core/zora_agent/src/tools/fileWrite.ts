import { t } from "../i18n/locale";
import { throwIfAborted, type Tool } from "./types";
import fs from "fs";
import path from "path";
import { resolveWorkspacePath } from "../host";

export class FileWriteTool implements Tool {
  name = "file.write";
  get description() { return t("tool.file.write"); }
  risk = "medium" as const;
  get inputSchema() {
    return {
      type: "object",
      properties: {
        path: {
          type: "string",
          description: t("argument.writePath")
        },
        content: {
          type: "string",
          description: t("argument.writeContent")
        }
      },
      required: ["path", "content"]
    };
  }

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
