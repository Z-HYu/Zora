import fs from "fs";
import path from "path";
import { zoraPaths } from "../host";

export const ARTIFACT_URI_PREFIX = "artifact://";

const DEFAULT_OFFLOAD_THRESHOLD = 2000;
const PREVIEW_CHARS = 600;

let overrideArtifactsDir: string | null = null;

/**
 * Tests can inject a temporary artifacts directory so offload tests stay
 * isolated from `~/.zora/artifacts`. Pass `null` to restore the default.
 */
export function setArtifactsDir(dir: string | null): void {
  overrideArtifactsDir = dir;
}

export function getArtifactsDir(): string {
  return overrideArtifactsDir
    ? path.resolve(overrideArtifactsDir)
    : zoraPaths.artifacts;
}

function isInsideRoot(root: string, target: string): boolean {
  const rootResolved = path.resolve(root);
  const targetResolved = path.resolve(target);
  const relative = path.relative(rootResolved, targetResolved);
  if (relative === "") return true;
  if (path.isAbsolute(relative)) return false;
  if (relative === "..") return false;
  if (relative.startsWith(`..${path.sep}`)) return false;

  const prefix = rootResolved.endsWith(path.sep)
    ? rootResolved
    : rootResolved + path.sep;
  if (process.platform === "win32") {
    return targetResolved.toLowerCase().startsWith(prefix.toLowerCase());
  }
  return targetResolved.startsWith(prefix);
}

export function isArtifactPath(userPath: string): boolean {
  if (typeof userPath !== "string" || userPath.length === 0) return false;
  if (userPath.startsWith(ARTIFACT_URI_PREFIX)) return true;
  if (path.isAbsolute(userPath) && isInsideRoot(getArtifactsDir(), userPath)) {
    return true;
  }
  return false;
}

/**
 * Safely resolves an `artifact://...` URI (or an absolute path strictly inside
 * `getArtifactsDir()`) without allowing path traversal.
 */
export function resolveArtifactPath(userPath: string): string {
  const err = () =>
    new Error(
      `Security Violation: Path "${userPath}" is outside of artifacts boundaries.`
    );

  if (typeof userPath !== "string" || userPath.length === 0) {
    throw err();
  }
  if (userPath.includes("\0")) {
    throw err();
  }

  const root = path.resolve(getArtifactsDir());
  let target: string;

  if (userPath.startsWith(ARTIFACT_URI_PREFIX)) {
    const inner = userPath.slice(ARTIFACT_URI_PREFIX.length);
    if (!inner || path.isAbsolute(inner)) {
      throw err();
    }
    target = path.resolve(root, inner);
  } else if (path.isAbsolute(userPath)) {
    target = path.resolve(userPath);
  } else {
    throw err();
  }

  if (!isInsideRoot(root, target)) {
    throw err();
  }
  return target;
}

export type SourceMeta = Record<string, string | number | boolean>;

export interface OffloadResult {
  offloaded: boolean;
  summary: string;
  artifactRelPath?: string;
  artifactAbsPath?: string;
  totalChars: number;
  totalLines: number;
}

export function readArtifactSourceMeta(artifactUri: string): SourceMeta | undefined {
  try {
    const absPath = resolveArtifactPath(artifactUri);
    const metaPath = `${absPath}.meta.json`;
    if (!fs.existsSync(metaPath)) return undefined;
    const parsed = JSON.parse(fs.readFileSync(metaPath, "utf8")) as {
      source?: unknown;
    };
    if (!parsed?.source || typeof parsed.source !== "object" || Array.isArray(parsed.source)) {
      return undefined;
    }
    const clean: SourceMeta = {};
    for (const [k, v] of Object.entries(parsed.source)) {
      if (typeof v === "string" || typeof v === "number" || typeof v === "boolean") {
        clean[k] = v;
      }
    }
    return Object.keys(clean).length > 0 ? clean : undefined;
  } catch {
    return undefined;
  }
}

function serializeToolOutput(raw: unknown): string {
  if (typeof raw === "string") return raw;
  if (raw && typeof raw === "object" && !Array.isArray(raw)) {
    const obj = raw as Record<string, unknown>;
    if (typeof obj["content"] === "string") {
      return obj["content"];
    }
    if (typeof obj["stdout"] === "string" || typeof obj["stderr"] === "string") {
      const parts: string[] = [];
      if (obj["exitCode"] !== undefined) {
        parts.push(`exitCode=${String(obj["exitCode"])}`);
      }
      if (typeof obj["stdout"] === "string" && obj["stdout"].length > 0) {
        parts.push(obj["stdout"]);
      }
      if (typeof obj["stderr"] === "string" && obj["stderr"].length > 0) {
        parts.push(`[stderr]\n${obj["stderr"]}`);
      }
      return parts.join("\n");
    }
  }
  try {
    return JSON.stringify(raw, null, 2);
  } catch {
    return String(raw);
  }
}

/**
 * Offloads oversized tool outputs onto disk inside `~/.zora/users/<userId>/artifacts/<runId>/`
 * so the user's workspace stays clean while the model receives a concise preview,
 * line count, and readable `artifact://` URI.
 */
export function offloadLargeToolOutput(
  runId: string,
  toolCallId: string,
  toolName: string,
  rawResult: unknown,
  threshold = DEFAULT_OFFLOAD_THRESHOLD,
  sourceMeta?: SourceMeta
): OffloadResult {
  const fullText = serializeToolOutput(rawResult);
  const totalLines = fullText ? fullText.split("\n").length : 0;

  if (fullText.length <= threshold) {
    return {
      offloaded: false,
      summary: fullText,
      totalChars: fullText.length,
      totalLines
    };
  }

  const safeRun = runId.replace(/[^a-zA-Z0-9_-]/g, "_");
  const safeCall = toolCallId.replace(/[^a-zA-Z0-9_-]/g, "_");
  const artifactUri = `${ARTIFACT_URI_PREFIX}${safeRun}/${safeCall}.txt`;

  try {
    const absPath = path.join(getArtifactsDir(), safeRun, `${safeCall}.txt`);
    fs.mkdirSync(path.dirname(absPath), { recursive: true });
    fs.writeFileSync(absPath, fullText, "utf8");
    if (sourceMeta && Object.keys(sourceMeta).length > 0) {
      fs.writeFileSync(
        `${absPath}.meta.json`,
        JSON.stringify({ source: sourceMeta }),
        "utf8"
      );
    }

    const head = fullText.slice(0, PREVIEW_CHARS);
    const summary = [
      `[tool_output_offloaded tool=${toolName} chars=${fullText.length} lines=${totalLines} path=${artifactUri}]`,
      head,
      `…(truncated; use file.read with {"path":"${artifactUri}","offset":1,"limit":80} for lines, or {"path":"${artifactUri}","charOffset":0,"charLimit":3000} for raw/single-line chunks)`
    ].join("\n");

    return {
      offloaded: true,
      summary,
      artifactRelPath: artifactUri,
      artifactAbsPath: absPath,
      totalChars: fullText.length,
      totalLines
    };
  } catch {
    // Fallback to safe bounded truncation if artifacts dir is read-only
    return {
      offloaded: false,
      summary: fullText.slice(0, threshold) + "…[truncated]",
      totalChars: fullText.length,
      totalLines
    };
  }
}
