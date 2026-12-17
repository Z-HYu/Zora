import { throwIfAborted, type Tool } from "./types";
import fs from "fs";
import { resolveWorkspacePath } from "../host";
import { isArtifactPath, resolveArtifactPath } from "../agent/artifacts";

const MAX_READ_LIMIT = 500;
const MAX_CHAR_LIMIT = 8000;

export interface FileReadResult {
  content: string;
  totalLines: number;
  totalChars: number;
  startLine: number;
  endLine: number;
  hasMore: boolean;
  charOffset?: number;
  charEnd?: number;
}

export class FileReadTool implements Tool {
  name = "file.read";
  description =
    "Read the contents of a local file within the workspace or an offloaded artifact URI (artifact://...). Supports line pagination (offset/limit) and character pagination (charOffset/charLimit).";
  risk = "low" as const;
  inputSchema = {
    type: "object",
    properties: {
      path: {
        type: "string",
        description:
          "The relative path from the workspace root, or an artifact://... URI for offloaded tool output."
      },
      offset: {
        type: "number",
        description:
          "Optional 1-based starting line number (default 1). Recommended for multiline files or artifacts."
      },
      limit: {
        type: "number",
        description:
          "Optional maximum number of lines to return (clamped to 1..500)."
      },
      charOffset: {
        type: "number",
        description:
          "Optional 0-based character offset (use instead of offset/limit for minified or ultra-long single-line files)."
      },
      charLimit: {
        type: "number",
        description:
          "Optional maximum characters to return when paging by character (clamped to 1..8000, default 3000)."
      }
    },
    required: ["path"]
  };

  async execute(
    input: {
      path: string;
      offset?: number;
      limit?: number;
      charOffset?: number;
      charLimit?: number;
    },
    signal?: AbortSignal
  ): Promise<FileReadResult> {
    throwIfAborted(signal);
    const targetPath = isArtifactPath(input.path)
      ? resolveArtifactPath(input.path)
      : resolveWorkspacePath(input.path);

    if (!fs.existsSync(targetPath)) {
      throw new Error(`File not found: ${input.path}`);
    }

    const file = Bun.file(targetPath);
    const fullText = await file.text();
    const totalChars = fullText.length;
    const lines = totalChars === 0 ? [] : fullText.split("\n");
    const totalLines = lines.length;

    if (input.charOffset !== undefined || input.charLimit !== undefined) {
      const isHighSurrogate = (code: number) => code >= 0xd800 && code <= 0xdbff;
      const isLowSurrogate = (code: number) => code >= 0xdc00 && code <= 0xdfff;

      let charOffset = Math.max(0, Math.floor(input.charOffset ?? 0));
      if (
        charOffset > 0 &&
        charOffset < totalChars &&
        isLowSurrogate(fullText.charCodeAt(charOffset)) &&
        isHighSurrogate(fullText.charCodeAt(charOffset - 1))
      ) {
        charOffset -= 1;
      }

      const clampedCharLimit =
        input.charLimit === undefined
          ? 3000
          : Math.min(MAX_CHAR_LIMIT, Math.max(1, Math.floor(input.charLimit)));

      if (totalChars === 0 || charOffset >= totalChars) {
        return {
          content: "",
          totalLines,
          totalChars,
          startLine: totalLines,
          endLine: totalLines,
          hasMore: false,
          charOffset,
          charEnd: totalChars
        };
      }

      let charEnd = Math.min(totalChars, charOffset + clampedCharLimit);
      if (
        charEnd < totalChars &&
        charEnd > charOffset &&
        isHighSurrogate(fullText.charCodeAt(charEnd - 1)) &&
        isLowSurrogate(fullText.charCodeAt(charEnd))
      ) {
        if (charEnd - 1 > charOffset) {
          charEnd -= 1;
        } else {
          charEnd += 1;
        }
      }

      const slice = fullText.slice(charOffset, charEnd);
      const startLine = fullText.slice(0, charOffset).split("\n").length;
      const endLine = startLine + slice.split("\n").length - 1;

      return {
        content: slice,
        totalLines,
        totalChars,
        startLine,
        endLine,
        hasMore: charEnd < totalChars,
        charOffset,
        charEnd
      };
    }

    if (input.offset === undefined && input.limit === undefined) {
      return {
        content: fullText,
        totalLines,
        totalChars,
        startLine: totalLines === 0 ? 0 : 1,
        endLine: totalLines,
        hasMore: false
      };
    }

    const startLine = Math.max(1, Math.floor(input.offset ?? 1));
    const clampedLimit =
      input.limit === undefined
        ? MAX_READ_LIMIT
        : Math.min(MAX_READ_LIMIT, Math.max(1, Math.floor(input.limit)));

    if (totalLines === 0 || startLine > totalLines) {
      return {
        content: "",
        totalLines,
        totalChars,
        startLine: totalLines === 0 ? 0 : startLine,
        endLine: totalLines,
        hasMore: false
      };
    }

    const startIdx = startLine - 1;
    const slice = lines.slice(startIdx, startIdx + clampedLimit);
    const endLine = startIdx + slice.length;

    return {
      content: slice.join("\n"),
      totalLines,
      totalChars,
      startLine,
      endLine,
      hasMore: endLine < totalLines
    };
  }
}
