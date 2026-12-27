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

function asciiAt(bytes: Uint8Array, offset: number, expected: string): boolean {
  if (offset + expected.length > bytes.length) return false;
  for (let i = 0; i < expected.length; i++) {
    if (bytes[offset + i] !== expected.charCodeAt(i)) return false;
  }
  return true;
}

export function detectImageMime(bytes: Uint8Array, fallback = "application/octet-stream"): string {
  if (
    bytes.length >= 8 &&
    bytes[0] === 0x89 &&
    bytes[1] === 0x50 &&
    bytes[2] === 0x4e &&
    bytes[3] === 0x47
  ) {
    return "image/png";
  }
  if (bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
    return "image/jpeg";
  }
  if (bytes.length >= 12 && asciiAt(bytes, 0, "RIFF") && asciiAt(bytes, 8, "WEBP")) {
    return "image/webp";
  }
  if (bytes.length >= 6 && (asciiAt(bytes, 0, "GIF87a") || asciiAt(bytes, 0, "GIF89a"))) {
    return "image/gif";
  }
  return fallback;
}

function readUint16BE(bytes: Uint8Array, offset: number): number {
  return ((bytes[offset]! << 8) | bytes[offset + 1]!) >>> 0;
}

function readUint32BE(bytes: Uint8Array, offset: number): number {
  return (
    ((bytes[offset]! << 24) |
      (bytes[offset + 1]! << 16) |
      (bytes[offset + 2]! << 8) |
      bytes[offset + 3]!) >>>
    0
  );
}

function readUint16LE(bytes: Uint8Array, offset: number): number {
  return (bytes[offset]! | (bytes[offset + 1]! << 8)) >>> 0;
}

function readUint24LE(bytes: Uint8Array, offset: number): number {
  return (bytes[offset]! | (bytes[offset + 1]! << 8) | (bytes[offset + 2]! << 16)) >>> 0;
}

export function probeImageDimensions(
  bytes: Uint8Array,
  mime: string
): { width?: number; height?: number } {
  const actualMime = detectImageMime(bytes, mime);

  if (actualMime === "image/png" && bytes.length >= 24 && asciiAt(bytes, 12, "IHDR")) {
    const width = readUint32BE(bytes, 16);
    const height = readUint32BE(bytes, 20);
    return width > 0 && height > 0 ? { width, height } : {};
  }

  if (actualMime === "image/jpeg" && bytes.length >= 4 && bytes[0] === 0xff && bytes[1] === 0xd8) {
    let i = 2;
    while (i + 3 < bytes.length) {
      if (bytes[i] !== 0xff) {
        i += 1;
        continue;
      }
      while (i < bytes.length && bytes[i] === 0xff) i += 1;
      if (i >= bytes.length) break;
      const marker = bytes[i]!;
      i += 1;
      if (marker === 0xd8 || marker === 0xd9 || (marker >= 0xd0 && marker <= 0xd7) || marker === 0x01) {
        continue;
      }
      if (i + 1 >= bytes.length) break;
      const segmentLen = readUint16BE(bytes, i);
      if (segmentLen < 2 || i + segmentLen > bytes.length) break;
      if ((marker === 0xc0 || marker === 0xc1 || marker === 0xc2) && segmentLen >= 7) {
        const height = readUint16BE(bytes, i + 3);
        const width = readUint16BE(bytes, i + 5);
        return width > 0 && height > 0 ? { width, height } : {};
      }
      i += segmentLen;
    }
    return {};
  }

  if (actualMime === "image/webp" && bytes.length >= 30 && asciiAt(bytes, 8, "WEBP")) {
    if (asciiAt(bytes, 12, "VP8X") && bytes.length >= 30) {
      const width = readUint24LE(bytes, 24) + 1;
      const height = readUint24LE(bytes, 27) + 1;
      return width > 0 && height > 0 ? { width, height } : {};
    }
    if (asciiAt(bytes, 12, "VP8L") && bytes.length >= 25) {
      const b0 = bytes[21]!;
      const b1 = bytes[22]!;
      const b2 = bytes[23]!;
      const b3 = bytes[24]!;
      const bits = (b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)) >>> 0;
      const width = (bits & 0x3fff) + 1;
      const height = ((bits >> 14) & 0x3fff) + 1;
      return width > 0 && height > 0 ? { width, height } : {};
    }
    if (asciiAt(bytes, 12, "VP8 ") && bytes.length >= 30) {
      const width = readUint16LE(bytes, 26) & 0x3fff;
      const height = readUint16LE(bytes, 28) & 0x3fff;
      return width > 0 && height > 0 ? { width, height } : {};
    }
  }

  if (actualMime === "image/gif" && bytes.length >= 10) {
    const width = readUint16LE(bytes, 6);
    const height = readUint16LE(bytes, 8);
    return width > 0 && height > 0 ? { width, height } : {};
  }

  return {};
}

export function extForImageMime(mime: string): string {
  switch (mime.toLowerCase()) {
    case "image/jpeg":
      return "jpg";
    case "image/webp":
      return "webp";
    case "image/gif":
      return "gif";
    case "image/png":
    default:
      return "png";
  }
}

export interface SaveBinaryArtifactInput {
  runId: string;
  toolCallId: string;
  toolName: string;
  artifactId: string;
  bytes: Uint8Array;
  mime: string;
  width?: number;
  height?: number;
  modelId?: string;
  provider?: string;
  prompt?: string;
  revisedPrompt?: string;
}

export interface SavedBinaryArtifact {
  artifactId: string;
  uri: string;
  absPath: string;
  mime: string;
  bytes: number;
  width?: number;
  height?: number;
}

export function saveBinaryArtifact(input: SaveBinaryArtifactInput): SavedBinaryArtifact {
  const safeRun = input.runId.replace(/[^a-zA-Z0-9_-]/g, "_");
  const safeArtifactId = input.artifactId.replace(/[^a-zA-Z0-9_-]/g, "_");
  const mime = detectImageMime(input.bytes, input.mime);
  const ext = extForImageMime(mime);
  const fileName = `${safeArtifactId}.${ext}`;
  const relUri = `${ARTIFACT_URI_PREFIX}${safeRun}/${fileName}`;
  const absPath = path.join(getArtifactsDir(), safeRun, fileName);

  const dims =
    input.width && input.height
      ? { width: input.width, height: input.height }
      : probeImageDimensions(input.bytes, mime);

  fs.mkdirSync(path.dirname(absPath), { recursive: true });
  fs.writeFileSync(absPath, input.bytes);
  fs.writeFileSync(
    `${absPath}.meta.json`,
    JSON.stringify(
      {
        artifactId: input.artifactId,
        runId: input.runId,
        toolCallId: input.toolCallId,
        toolName: input.toolName,
        mime,
        bytes: input.bytes.byteLength,
        width: dims.width,
        height: dims.height,
        modelId: input.modelId,
        provider: input.provider,
        prompt: input.prompt,
        revisedPrompt: input.revisedPrompt,
        createdAt: Date.now()
      },
      null,
      2
    ),
    "utf8"
  );

  return {
    artifactId: input.artifactId,
    uri: relUri,
    absPath,
    mime,
    bytes: input.bytes.byteLength,
    width: dims.width,
    height: dims.height
  };
}
