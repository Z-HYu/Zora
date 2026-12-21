import fs from "node:fs";
import path from "node:path";
import { createHash } from "node:crypto";
import { z } from "zod";
import { toolRegistry } from "../tools/registry";

export class SkillError extends Error {
  constructor(public code: string, message: string) {
    super(message);
  }
}
export function check(ok: unknown, message: string, code = "INVALID_PACK"): asserts ok {
  if (!ok) throw new SkillError(code, message);
}

export const skillId = z.string().max(64).regex(/^[a-z0-9]+(?:-[a-z0-9]+)*$/);
const label = z.string().trim().min(1).max(128);
const description = z.string().trim().min(1).max(1024);
const version = z.string().max(96).regex(
  /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-[\w.-]+)?(?:\+[\w.-]+)?$/,
);
const names = z.array(label).max(100);
const manifest = z.object({
  schema_version: z.literal("zora.skill.v1"),
  id: skillId,
  name: label,
  description,
  version,
  triggers: names,
  capabilities: names,
  tools: names.default([]),
  permissions: z.array(z.object({
    id: label,
    risk: z.enum(["low", "medium", "high", "critical"]),
    reason: description,
  })).max(100),
  platforms: z.array(z.enum(["macos", "windows", "linux", "ios", "android"])).min(1),
  entry: z.string().max(240).regex(/^(?:[a-zA-Z0-9_-]+\/)*[a-zA-Z0-9_-]+\.md$/),
  mcp_dependencies: z.array(z.unknown()).optional(),
});
export type SkillMetadata = z.infer<typeof manifest>;
export interface Snapshot {
  metadata: SkillMetadata;
  digest: string;
  files: Map<string, Buffer>;
  instructions: string;
  blockers: string[];
}

export function compatibility(m: SkillMetadata): string[] {
  const platform = process.platform === "darwin"
    ? "macos"
    : process.platform === "win32"
    ? "windows"
    : "linux";
  const reasons = m.tools.filter((t) => !toolRegistry.getTool(t)).map((t) => "缺少工具 " + t);
  if (!m.platforms.includes(platform)) reasons.push("不支持当前平台");
  if (m.mcp_dependencies?.length) reasons.push("需要适配 MCP 依赖");
  if (m.permissions.some((p) => p.risk === "critical")) reasons.push("暂不支持 critical 权限");
  return reasons;
}

function regular(file: string, limit: number) {
  const stat = fs.lstatSync(file);
  check(stat.isFile() && stat.nlink === 1 && stat.size <= limit, "文件类型或大小不受支持");
  return stat;
}

function read(file: string, limit: number) {
  const stat = regular(file, limit);
  const fd = fs.openSync(file, fs.constants.O_RDONLY | (fs.constants.O_NOFOLLOW ?? 0));
  try {
    const opened = fs.fstatSync(fd);
    check(
      opened.ino === stat.ino && opened.dev === stat.dev && opened.size === stat.size,
      "文件已变化，请重新选择",
    );
    const bytes = Buffer.alloc(stat.size);
    check(fs.readSync(fd, bytes, 0, bytes.length, 0) === bytes.length, "读取技能文件失败");
    return bytes;
  } finally {
    fs.closeSync(fd);
  }
}

function parseManifest(bytes: Buffer) {
  const parsed = manifest.safeParse(JSON.parse(bytes.toString("utf8")));
  check(parsed.success, "skill.json 字段无效：" + (parsed.error?.issues[0]?.path.join(".") ?? ""));
  return parsed.data;
}

// Scanning a native directory never opens the instruction file.
export function checkEntry(root: string, name: string) {
  check(fs.lstatSync(root).isDirectory(), "版本目录丢失");
  check(manifest.shape.entry.safeParse(name).success, "入口无效");
  const entry = path.join(root, name);
  check(fs.realpathSync(entry) === path.join(fs.realpathSync(root), name), "入口路径不安全");
  check(regular(entry, 128 * 1024).size > 0, "技能入口为空");
}
export function indexNative(root: string) {
  check(fs.lstatSync(root).isDirectory(), "请选择普通目录");
  const metadata = parseManifest(read(path.join(root, "skill.json"), 64 * 1024));
  checkEntry(root, metadata.entry);
  return metadata;
}

export function snapshot(root: string, folder = path.basename(root)): Snapshot {
  check(path.isAbsolute(root) && fs.lstatSync(root).isDirectory(), "请选择本机技能目录");
  const files = new Map<string, Buffer>();
  const seen = new Set<string>();
  let left = 4 * 1024 * 1024;
  const base = fs.realpathSync(root);
  function visit(relative: string, depth: number) {
    check(depth <= 8, "技能目录层级过深");
    for (const name of fs.readdirSync(path.join(base, relative)).sort()) {
      check(!/[\\:\x00-\x1f]/.test(name) && !/[. ]$/.test(name), "不安全的文件名");
      const key = relative ? relative + "/" + name : name;
      const normalized = key.normalize("NFC").toLowerCase();
      check(!seen.has(normalized) && seen.size < 256 && key.length <= 480, "路径重复或包内文件过多");
      seen.add(normalized);
      const file = path.join(base, key);
      const stat = fs.lstatSync(file);
      check(!stat.isSymbolicLink() && fs.realpathSync(file) === file, "不允许链接或目录越界");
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
  const json = files.get("skill.json");
  check(json || !seen.has("skill.json"), "skill.json 必须为普通文件且名称大小写正确");
  check(!json || json.length <= 65536, "清单过大");
  let metadata = json ? parseManifest(json) : undefined;
  const entry = files.get(metadata?.entry ?? "SKILL.md");
  check(entry && entry.length <= 128 * 1024, "缺少入口文件或正文过大");
  let instructions = new TextDecoder("utf-8", { fatal: true }).decode(entry).trim();
  const blockers: string[] = [];
  if (!metadata) {
    const header = /^---\r?\n([\s\S]*?)\r?\n---(?:\r?\n|$)/.exec(instructions);
    check(header && header[1]!.length <= 16384, "SKILL.md 缺少有效的 YAML 头");
    const info = z.object({
      name: skillId,
      description,
      metadata: z.record(z.string()).optional(),
      "allowed-tools": z.string().optional(),
      compatibility: z.string().optional(),
    }).safeParse(Bun.YAML.parse(header[1]!));
    check(info.success && info.data.name === folder, "请检查 name、目录名和 description");
    const data = info.data;
    if (data["allowed-tools"]?.trim()) blockers.push("需要映射工具 " + data["allowed-tools"]);
    if (data.compatibility?.trim()) blockers.push("需要确认环境依赖 " + data.compatibility);
    metadata = {
      schema_version: "zora.skill.v1",
      id: folder,
      name: folder,
      description: data.description,
      version: version.safeParse(data.metadata?.["version"]).data ?? digest.slice(0, 12),
      tools: [],
      capabilities: [],
      triggers: [],
      permissions: [],
      entry: "SKILL.md",
      platforms: ["windows", "macos", "linux"],
    };
    instructions = instructions.slice(header[0].length).trim();
  }
  check(instructions, "技能正文不能为空");
  if (/\b(?:scripts|references|assets)\/[\w.-]+/.test(instructions)) {
    blockers.push("正文依赖包内资源，需要适配");
  }
  return { metadata, instructions, files, digest, blockers: [...blockers, ...compatibility(metadata)] };
}
