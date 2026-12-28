import type { AgentMessage } from "../run/state";

function record(value: unknown): value is Record<string, unknown> {
  return !!value && typeof value === "object" && !Array.isArray(value);
}

// Cursors describe the original file, even when just this page is saved as an artifact.
export function fileReadPage(value: unknown, path?: string) {
  if (!record(value) || typeof value["content"] !== "string") return undefined;
  const source: Record<string, string | number | boolean> = {};
  const originalPath = path ?? value["path"];
  if (typeof originalPath === "string") source["path"] = originalPath;
  for (const key of ["charOffset", "charEnd", "hasMore", "startLine", "endLine", "totalChars", "totalLines"]) {
    const field = value[key];
    if (typeof field === "number" || typeof field === "boolean") source[key] = field;
  }
  const header = Object.entries(source).map(([key, field]) => `${key}=${field}`).join(" ");
  return { source, header };
}

// Keep navigation and outcome metadata ahead of the potentially long body.
// The actual tool output remains available in the tool log or its artifact.
export function toolEvidence(name: string, value: unknown, path?: string): string {
  if (!record(value)) return typeof value === "string" ? value : JSON.stringify(value) ?? "";
  if (name === "file_read" && typeof value["content"] === "string") {
    const header = fileReadPage(value, path)?.header;
    return header ? header + "\n" + value["content"] : value["content"];
  }
  if (name === "shell_run" && typeof value["exitCode"] === "number") {
    const code = value["exitCode"];
    return [
      `${code === 0 ? "" : "ERROR: "}exitCode=${code}`,
      value["stderr"] && `stderr: ${value["stderr"]}`,
      value["stdout"] && `stdout: ${value["stdout"]}`
    ].filter(Boolean).join("\n");
  }
  if (name === "file_write" && value["path"]) {
    return `path=${value["path"]} success=${value["success"]}`;
  }
  if (name === "image_generate" && value["uri"]) {
    const count = Array.isArray(value["images"]) ? value["images"].length : 1;
    const dims =
      typeof value["width"] === "number" && typeof value["height"] === "number"
        ? ` size=${value["width"]}x${value["height"]}`
        : "";
    const params = value["parameters"];
    const warnings = record(params) && Array.isArray(params["warnings"]) ? params["warnings"] : [];
    const note = warnings.length ? " warnings=" + warnings.join(",") : "";
    return `uri=${value["uri"]} path=${value["path"] ?? ""}${dims} bytes=${value["bytes"] ?? 0} model=${value["model"] ?? ""} count=${count}${note}`;
  }
  if (name === "memory_search" && Array.isArray(value["hits"])) {
    const hits = value["hits"].filter(record);
    return [`hits=${hits.length}`, ...hits.map(hit =>
      `[${hit["id"] ?? ""} ${hit["source"] ?? hit["kind"] ?? ""}] ${hit["snippet"] ?? hit["summary"] ?? ""}`
    )].join("\n");
  }
  return JSON.stringify(value);
}

export function messageEvidence(msg: AgentMessage): string {
  if (!msg.content.trimStart().startsWith("{")) return msg.content;
  try {
    return toolEvidence(msg.toolName ?? "", JSON.parse(msg.content));
  } catch {
    return msg.content;
  }
}
