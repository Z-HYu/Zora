import { t } from "../i18n/locale";
import fs from "node:fs";
import path from "node:path";
import { createHash } from "node:crypto";
import { z } from "zod";
import { toolRegistry } from "../tools/registry";
import { normalizeToolNames } from "../tools/tool-name";
import { managementTools } from "./selfManagementIntent";

export class SkillError extends Error {
  constructor(public code: string, message: string) {
    super(message);
  }
}
export function check(ok: unknown, message: string, code = "INVALID_PACK"): asserts ok {
  if (!ok) throw new SkillError(code, message);
}

export const skillId = z.string().max(64).regex(/^[a-z0-9]+(?:-[a-z0-9]+)*$/);
const descriptionSchema = z.string().trim().min(1).max(1024);
const semverSchema = z.string().max(96).regex(
  /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-[\w.-]+)?(?:\+[\w.-]+)?$/,
);

const PLATFORMS = ["macos", "windows", "linux", "ios", "android"] as const;
export type Platform = (typeof PLATFORMS)[number];
const platformSet = new Set<string>(PLATFORMS);

export interface SkillPermission {
  id: string;
  risk: "low" | "medium" | "high" | "critical";
  reason: string;
}

export interface SkillMetadata {
  id: string;
  name: string;
  description: string;
  version: string;
  license?: string;
  compatibility?: string;
  triggers: string[];
  capabilities: string[];
  tools: string[];
  permissions: SkillPermission[];
  platforms: Platform[];
  entry: "SKILL.md";
}

export interface Snapshot {
  metadata: SkillMetadata;
  digest: string;
  files: Map<string, Buffer>;
  instructions: string;
  readonly blockers: string[];
  readonly usesResources: boolean;
}

const frontmatterSchema = z.object({
  name: skillId,
  description: descriptionSchema,
  license: z.string().trim().min(1).max(128).optional(),
  compatibility: z.string().trim().min(1).max(500).optional(),
  metadata: z
    .record(z.union([z.string(), z.number(), z.boolean()]).transform(String))
    .optional(),
  "allowed-tools": z.string().max(2048).optional(),
});

function splitUnique(raw: string | undefined, pattern: RegExp): string[] {
  if (!raw?.trim()) return [];
  const seen = new Set<string>();
  const out: string[] = [];
  for (const item of raw.split(pattern)) {
    const trimmed = item.trim();
    if (!trimmed || seen.has(trimmed)) continue;
    seen.add(trimmed);
    out.push(trimmed);
    if (out.length >= 100) break;
  }
  return out;
}

function declaredPlatforms(value?: string): Platform[] | undefined {
  const parts = splitUnique(value, /[,，、/\s]+/).map((p) => p.toLowerCase());
  if (parts.length && parts.every((p) => platformSet.has(p))) return parts as Platform[];
  return undefined;
}

export function compatibility(
  m: SkillMetadata,
  options?: { isBuiltin?: boolean; usesResources?: boolean },
): string[] {
  const platform: Platform = process.platform === "darwin"
    ? "macos"
    : process.platform === "win32"
    ? "windows"
    : "linux";
  const reasons: string[] = [];
  if (m.compatibility && !declaredPlatforms(m.compatibility)) {
    reasons.push(t("skill.environment", m.compatibility));
  }
  if (options?.usesResources) reasons.push(t("skill.resources"));
  for (const toolName of normalizeToolNames(m.tools)) {
    if (!toolRegistry.getTool(toolName)) {
      reasons.push(t("skill.missingTool", toolName));
    } else if (!options?.isBuiltin && managementTools.has(toolName)) {
      reasons.push(t("skill.restrictedTool", toolName));
    }
  }
  if (!m.platforms.includes(platform)) reasons.push(t("skill.platform"));
  if (m.permissions.some((p) => p.risk === "critical")) reasons.push(t("skill.critical"));
  return reasons;
}

function regular(file: string, limit: number) {
  const stat = fs.lstatSync(file);
  check(stat.isFile() && stat.nlink === 1 && stat.size <= limit, t("skill.file"));
  return stat;
}

function read(file: string, limit: number) {
  const stat = regular(file, limit);
  const fd = fs.openSync(file, fs.constants.O_RDONLY | (fs.constants.O_NOFOLLOW ?? 0));
  try {
    const opened = fs.fstatSync(fd);
    check(
      opened.ino === stat.ino && opened.dev === stat.dev && opened.size === stat.size,
      t("skill.fileChanged"),
    );
    const bytes = Buffer.alloc(stat.size);
    check(fs.readSync(fd, bytes, 0, bytes.length, 0) === bytes.length, t("skill.read"));
    return bytes;
  } finally {
    fs.closeSync(fd);
  }
}

export function parseSkillMarkdown(
  rawText: string,
  folder: string,
  fallbackVersion: string,
): { metadata: SkillMetadata; instructions: string; blockers: string[] } {
  const text = rawText.trim();
  const header = /^---\r?\n([\s\S]*?)\r?\n---(?:\r?\n|$)/.exec(text);
  check(header && header[1]!.length <= 16384, t("skill.yamlMissing"));

  let parsedYaml: unknown;
  try {
    parsedYaml = Bun.YAML.parse(header[1]!);
  } catch {
    throw new SkillError("INVALID_PACK", t("skill.yamlInvalid"));
  }
  const info = frontmatterSchema.safeParse(parsedYaml);
  check(
    info.success && info.data.name === folder,
    t("skill.header"),
  );
  const data = info.data;
  const instructions = text.slice(header[0].length).trim();
  check(instructions, t("skill.noInstructions"));

  const declared = declaredPlatforms(data.compatibility);
  const platforms: Platform[] = declared ?? ["macos", "windows", "linux"];
  const blockers = data.compatibility && !declared ? [t("skill.environment", data.compatibility)] : [];

  const tools = splitUnique(data["allowed-tools"], /\s+/);
  const triggers = splitUnique(data.metadata?.["triggers"], /[,，\n]/);
  const displayName = data.metadata?.["display-name"]?.trim();
  const ver = semverSchema.safeParse(data.metadata?.["version"]).data ?? fallbackVersion;

  const metadata: SkillMetadata = {
    id: folder,
    name: displayName || folder,
    description: data.description,
    version: ver,
    ...(data.license ? { license: data.license } : {}),
    ...(data.compatibility ? { compatibility: data.compatibility } : {}),
    triggers,
    capabilities: [...tools],
    tools,
    permissions: [],
    platforms,
    entry: "SKILL.md",
  };
  return { metadata, instructions, blockers };
}

export function checkEntry(root: string, name = "SKILL.md") {
  check(fs.lstatSync(root).isDirectory(), t("skill.directoryMissing"));
  check(name === "SKILL.md", t("skill.entry"));
  const entry = path.join(root, name);
  check(fs.realpathSync(entry) === path.join(fs.realpathSync(root), name), t("skill.entryPath"));
  check(regular(entry, 128 * 1024).size > 0, t("skill.entryEmpty"));
}

function hashSingleFile(name: string, bytes: Buffer): string {
  const hash = createHash("sha256");
  hash.update(JSON.stringify([name, bytes.length])).update(bytes);
  return hash.digest("hex");
}

// Scanning a directory only opens SKILL.md and never stores instructions in the index.
export function indexSkill(root: string, folder = path.basename(root)): SkillMetadata {
  check(fs.lstatSync(root).isDirectory(), t("skill.folder"));
  checkEntry(root, "SKILL.md");
  const bytes = read(path.join(root, "SKILL.md"), 128 * 1024);
  const raw = new TextDecoder("utf-8", { fatal: true }).decode(bytes);
  return parseSkillMarkdown(raw, folder, hashSingleFile("SKILL.md", bytes).slice(0, 12)).metadata;
}

export function snapshot(
  root: string,
  folder = path.basename(root),
  options?: { isBuiltin?: boolean },
): Snapshot {
  check(path.isAbsolute(root) && fs.lstatSync(root).isDirectory(), t("skill.localFolder"));
  const files = new Map<string, Buffer>();
  const seen = new Set<string>();
  let left = 4 * 1024 * 1024;
  const base = fs.realpathSync(root);
  function visit(relative: string, depth: number) {
    check(depth <= 8, t("skill.depth"));
    for (const name of fs.readdirSync(path.join(base, relative)).sort()) {
      check(!/[\\:\x00-\x1f]/.test(name) && !/[. ]$/.test(name), t("skill.filename"));
      const key = relative ? relative + "/" + name : name;
      const normalized = key.normalize("NFC").toLowerCase();
      check(!seen.has(normalized) && seen.size < 256 && key.length <= 480, t("skill.paths"));
      seen.add(normalized);
      const file = path.join(base, key);
      const stat = fs.lstatSync(file);
      check(!stat.isSymbolicLink() && fs.realpathSync(file) === file, t("skill.links"));
      if (stat.isDirectory()) visit(key, depth + 1);
      else {
        const bytes = read(file, Math.min(left, 1024 * 1024));
        left -= bytes.length;
        files.set(key, bytes);
      }
    }
  }
  visit("", 0);
  const hash = createHash("sha256");
  for (const [name, bytes] of files) hash.update(JSON.stringify([name, bytes.length])).update(bytes);
  const digest = hash.digest("hex");
  const entry = files.get("SKILL.md");
  check(entry && entry.length <= 128 * 1024, t("skill.size"));
  const raw = new TextDecoder("utf-8", { fatal: true }).decode(entry);
  const { metadata, instructions } = parseSkillMarkdown(raw, folder, digest.slice(0, 12));
  const usesResources = /\b(?:scripts|references|assets)\/[\w.-]+/.test(instructions);
  return {
    metadata,
    instructions,
    files,
    digest,
    usesResources,
    // A preview and its commit may arrive in different languages.
    get blockers() { return compatibility(metadata, { ...options, usesResources }); },
  };
}
