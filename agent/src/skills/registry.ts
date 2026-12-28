import { t } from "../i18n/locale";
import fs from "node:fs";
import path from "node:path";
import { createHash, randomUUID } from "node:crypto";
import { sqlite } from "../database/db";
import { skillRepository } from "../database/repository";
import { zoraPaths } from "../host";
import { normalizeToolNames } from "../tools/tool-name";
import {
  check,
  checkEntry,
  compatibility,
  indexSkill,
  SkillError,
  type SkillMetadata,
  type Snapshot,
  snapshot,
} from "./pack";

export type { SkillMetadata } from "./pack";
type Source = "builtin" | "managed" | "legacy";
interface Row {
  id: string;
  source: Source;
  origin: string;
  digest: string | null;
  path: string;
  metadata_json: string;
  enabled: number;
  auto: number;
  revision: number;
  issue: string | null;
}
interface Version {
  metadata_json: string;
  digest: string;
  version: string;
  installed_at: number;
  path: string;
  skill_id: string;
}
export interface Activation {
  metadata: SkillMetadata;
  instructions: string;
  digest: string;
  path: string;
}
interface Preview {
  pack: Snapshot;
  origin: string;
  revision: number;
  expires: number;
  owner: object;
}
const root = path.join(zoraPaths.userHome, "skill-versions");
const packaged = import.meta.file === "index.js";
const builtins = packaged
  ? path.join(import.meta.dir, "skills")
  : path.resolve(import.meta.dir, "../../../skills");

function verifyRelease() {
  const manifest = JSON.parse(fs.readFileSync(path.join(import.meta.dir, "skills.json"), "utf8"));
  const ids = new Set<string>();
  for (const [name, digest] of Object.entries(manifest)) {
    check(/^[a-z0-9-]+\/SKILL\.md$/.test(name), t("skill.manifest"));
    check(
      createHash("sha256").update(fs.readFileSync(path.join(builtins, name))).digest("hex") === digest,
      t("skill.integrity"),
    );
    ids.add(name.split("/")[0]!);
  }
  check(ids.has("file-organizer") && ids.has("zora-self-management"), t("skill.missing"));
  for (const id of ids) {
    check(manifest[id + "/SKILL.md"], t("skill.incomplete"));
  }
  return ids;
}
const readRow = (id: string) => sqlite.query<Row, [string]>("SELECT * FROM skills WHERE id=?").get(id);
const rows = () => sqlite.query<Row, []>("SELECT * FROM skills ORDER BY name,id").all();
const versions = (id: string) =>
  sqlite.query<Version, [string]>(
    "SELECT * FROM skill_versions WHERE skill_id=? ORDER BY installed_at DESC,rowid DESC",
  ).all(id);

// Keep compatibility with issue values written before per-request localization.
const issueKeys = {
  "技能 ID 冲突": "skill.conflict",
  "版本目录丢失": "skill.directoryMissing",
  "技能已丢失或损坏": "skill.gone",
  "请通过导入原目录确认迁移": "skill.migrate",
  "文件已变化或损坏，请重新导入": "skill.reimport",
} as const;

function issueKey(value: string | null) {
  return value && Object.hasOwn(issueKeys, value) ? issueKeys[value as keyof typeof issueKeys] : value;
}

// 只在使用时转换旧工具名，保留原始元数据用于完整性校验。
function displayMetadata(raw: SkillMetadata, source: Source): SkillMetadata {
  const metadata = {
    ...raw,
    tools: normalizeToolNames(raw.tools),
    capabilities: normalizeToolNames(raw.capabilities ?? []),
  };
  if (source === "builtin") {
    if (metadata.id === "zora-self-management") {
      return { ...metadata, name: t("history.name"), description: t("history.description") };
    }
    if (metadata.id === "file-organizer") {
      return { ...metadata, name: t("organizer.name"), description: t("organizer.description") };
    }
  }
  return metadata;
}

function item(row: Row) {
  let metadata: SkillMetadata;
  try {
    metadata = JSON.parse(row.metadata_json);
    check(
      Array.isArray(metadata.tools) && Array.isArray(metadata.triggers) &&
        Array.isArray(metadata.platforms) && Array.isArray(metadata.permissions),
      t("skill.metadata"),
    );
  } catch {
    metadata = {
      id: row.id,
      name: row.id,
      description: t("skill.corrupt"),
      version: "—",
      triggers: [],
      tools: [],
      permissions: [],
      capabilities: [],
      platforms: [],
      entry: "SKILL.md",
    };
  }
  const issue = issueKey(row.issue);
  const knownIssue = Object.values(issueKeys).find((key) => key === issue);
  const blockers = compatibility(metadata, {
    isBuiltin: row.source === "builtin",
    usesResources: issue === "skill.resources" || !!issue?.includes("正文依赖包内资源，需要适配"),
  });
  const fallback = issue === "skill.dependencies" ? t("skill.dependencies") : issue;
  return {
    metadata: displayMetadata(metadata, row.source),
    source: row.source,
    path: row.path,
    revision: row.revision,
    digest: row.digest,
    enabled: !!row.enabled,
    auto: !!row.auto,
    issue: knownIssue ? t(knownIssue) : blockers.join(t("list.separator")) || fallback || "",
  };
}

export class SkillRegistry {
  private previews = new Map<string, Preview>();
  private pins = new Map<string, number>();
  private active = new Map<Activation, () => void>();
  private onRevoke(id: string) {
    for (const [pack, cancel] of this.active) if (pack.metadata.id === id) cancel();
  }

  scan() {
    fs.mkdirSync(root, { recursive: true });
    check(fs.lstatSync(root).isDirectory(), t("skill.managedDirectory"));
    const allowed = packaged ? verifyRelease() : null;
    const previous = rows();
    const seen = new Set<string>();
    const conflicts = new Set<string>();
    const errors: string[] = [];
    const candidates: { source: Source; dir: string; metadata: SkillMetadata }[] = [];
    for (const [source, dir] of [["builtin", builtins], ["legacy", zoraPaths.skills]] as const) {
      if (!fs.existsSync(dir) || !fs.lstatSync(dir).isDirectory()) continue;
      for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
        if (entry.name.startsWith(".") || (!entry.isDirectory() && !entry.isSymbolicLink())) continue;
        if (source === "builtin" && allowed && !allowed.has(entry.name)) continue;
        const folder = path.join(dir, entry.name);
        if (source === "legacy" && sqlite.query("SELECT 1 FROM skill_imports WHERE origin=?").get(folder)) {
          continue;
        }
        try {
          const metadata = indexSkill(folder, entry.name);
          if (seen.has(metadata.id)) {
            conflicts.add(metadata.id);
            continue;
          }
          seen.add(metadata.id);
          candidates.push({ source, dir: folder, metadata });
        } catch (e) {
          errors.push(entry.name + " · " + (e instanceof SkillError ? e.message : t("skill.invalid")));
        }
      }
    }
    sqlite.transaction(() => {
      for (const row of previous) {
        if (row.source === "managed") {
          let issue = issueKey(row.issue);
          if (issue === "skill.conflict" || issue === "skill.directoryMissing") issue = null;
          try {
            checkEntry(row.path, item(row).metadata.entry);
          } catch {
            issue = "skill.directoryMissing";
          }
          this.issue(row.id, seen.has(row.id) ? "skill.conflict" : issue);
        } else if (!seen.has(row.id)) this.issue(row.id, "skill.gone");
      }
      for (const { source, dir, metadata } of candidates) {
        const old = readRow(metadata.id);
        if (old?.source === "managed") continue;
        const json = JSON.stringify(metadata);
        const issue = conflicts.has(metadata.id)
          ? "skill.conflict"
          : source === "legacy"
          ? "skill.migrate"
          : null;
        if (old?.path === dir && old.metadata_json === json && old.source === source && old.issue === issue) {
          continue;
        }
        skillRepository.upsertSkill(
          metadata.id,
          metadata.name,
          metadata.version,
          metadata.description,
          dir,
          json,
        );
        sqlite.run("UPDATE skills SET source=?,origin=?,issue=?,revision=revision+1 WHERE id=?", [
          source,
          dir,
          issue,
          metadata.id,
        ]);
      }
    })();
    for (const row of rows()) if (row.issue) this.onRevoke(row.id);
    this.collect();
    return errors;
  }

  private issue(id: string, issue: string | null) {
    sqlite.run("UPDATE skills SET issue=?, revision=revision+1 WHERE id=? AND issue IS NOT ?", [
      issue,
      id,
      issue,
    ]);
  }
  getSkills() {
    return rows().map(item);
  }
  getSkill(id: string) {
    const row = readRow(id);
    return row ? item(row) : null;
  }
  require(id: string, revision?: number) {
    const row = readRow(id);
    check(row, t("skill.notFound"), "NOT_FOUND");
    check(revision === undefined || row.revision === revision, t("skill.refresh"), "STALE");
    return row;
  }

  detail(id: string, digest?: string) {
    const row = this.require(id);
    check(!digest || digest === row.digest, t("skill.version"), "STALE");
    const skill = item(row);
    const history = sqlite.query(
      "SELECT version,selection,status,created_at FROM skill_activations WHERE skill_id=? ORDER BY created_at DESC LIMIT 8",
    ).all(id);
    let instructions = "";
    let issue = skill.issue;
    if (row.source && issueKey(row.issue) !== "skill.conflict") {
      try {
        instructions = this.load(id, false).instructions;
      } catch {
        issue = t("skill.reimport");
        if (row.source === "managed") this.issue(id, "skill.reimport");
      }
    }
    return {
      ...skill.metadata,
      issue,
      instructions,
      history,
      versions: versions(id).map((v) => ({
        ...displayMetadata(JSON.parse(v.metadata_json), skill.source),
        digest: v.digest,
        version: v.version,
        installed_at: v.installed_at,
      })),
    };
  }

  load(id: string, active = true, checkDependencies = active): Activation {
    const row = this.require(id);
    if (active) check(row.enabled && !item(row).issue, t("skill.enable"), "UNAVAILABLE");
    const pack = snapshot(row.path, id, { isBuiltin: row.source === "builtin" });
    check(
      pack.metadata.id === id && (!row.digest || pack.digest === row.digest) &&
        JSON.stringify(pack.metadata) === row.metadata_json,
      t("skill.rescan"),
      "STALE",
    );
    if (checkDependencies) {
      const blockers = pack.blockers;
      check(!blockers.length, blockers.join(t("list.separator")));
    }
    return { metadata: displayMetadata(pack.metadata, row.source), digest: pack.digest, instructions: pack.instructions, path: row.path };
  }

  pin(pack: Activation, cancel: () => void) {
    this.active.set(pack, cancel);
    this.pins.set(pack.path, (this.pins.get(pack.path) ?? 0) + 1);
  }
  release(pack: Activation) {
    this.active.delete(pack);
    const count = this.pins.get(pack.path) ?? 0;
    if (count > 1) this.pins.set(pack.path, count - 1);
    else this.pins.delete(pack.path);
    if (this.getSkill(pack.metadata.id)?.digest !== pack.digest && pack.path.startsWith(root + path.sep)) {
      this.collect();
    }
  }
  valid(pack: Activation) {
    const current = this.getSkill(pack.metadata.id);
    if (!current?.enabled || current.issue) return false;
    try {
      return snapshot(pack.path, pack.metadata.id, { isBuiltin: current.source === "builtin" }).digest === pack.digest;
    } catch {
      return false;
    }
  }

  toggleSkill(id: string, enabled: boolean, revision?: number) {
    const row = this.require(id, revision);
    if (enabled) this.load(id, false, true);
    check(!enabled || !item(row).issue, t("skill.fix"));
    sqlite.run("UPDATE skills SET enabled=?,revision=revision+1 WHERE id=?", [Number(enabled), id]);
    if (!enabled) this.onRevoke(id);
  }
  configure(id: string, auto: boolean, revision: number) {
    this.require(id, revision);
    sqlite.run("UPDATE skills SET auto=?,revision=revision+1 WHERE id=?", [Number(auto), id]);
  }

  preview(origin: string, owner: object) {
    for (const [key, val] of this.previews) {
      if (val.expires <= Date.now() || val.owner === owner) this.previews.delete(key);
    }
    check(this.previews.size < 8, t("skill.limit"));
    check(path.isAbsolute(origin), t("skill.absolute"));
    origin = path.resolve(origin);
    check(!path.resolve(origin).startsWith(root + path.sep), t("skill.original"));
    const pack = snapshot(origin, path.basename(origin), { isBuiltin: false });
    const { metadata, digest, blockers, instructions } = pack;
    const old = readRow(metadata.id);
    check(
      old?.source !== "builtin" && !fs.existsSync(path.join(builtins, metadata.id)),
      t("skill.reserved"),
      "CONFLICT",
    );
    check(!old || old.origin === origin || old.digest === digest, t("skill.origin"), "CONFLICT");
    check(issueKey(old?.issue ?? null) !== "skill.conflict", t("skill.fixConflict"), "CONFLICT");
    const previous = old ? this.detail(old.id) : null;
    const current = readRow(metadata.id);
    const token = randomUUID();
    this.previews.set(token, {
      pack,
      origin,
      owner,
      expires: Date.now() + 300000,
      revision: current?.revision ?? -1,
    });
    return {
      token,
      ...displayMetadata(metadata, "managed"),
      instructions,
      digest,
      blockers,
      files: [...pack.files.keys()],
      previous,
      enabled: !!old?.enabled,
      unchanged: current?.digest === digest && !current?.issue,
    };
  }
  discard(owner: object) {
    for (const [key, val] of this.previews) if (val.owner === owner) this.previews.delete(key);
  }
  commit(token: string, owner: object, enabled: boolean) {
    const preview = this.previews.get(token);
    check(
      preview && preview.owner === owner && preview.expires > Date.now(),
      t("skill.expired"),
      "EXPIRED",
    );
    const { pack, origin, revision } = preview;
    const { metadata: m, digest, blockers } = pack;
    const old = readRow(m.id);
    check((old?.revision ?? -1) === revision, t("skill.stale"), "STALE");
    this.previews.delete(token);
    if (old?.digest === digest && !old.issue) return m.id;
    check(!enabled || !blockers.length, blockers.join(t("list.separator")));
    // Other compatibility issues can be derived from metadata without reopening SKILL.md.
    const issue = pack.usesResources ? "skill.resources" : blockers.length ? "skill.dependencies" : null;
    check(fs.lstatSync(root).isDirectory(), t("skill.managedDirectory"));
    const target = path.join(root, digest);
    if (fs.existsSync(target)) {
      let healthy = false;
      try {
        healthy = snapshot(target, m.id, { isBuiltin: false }).digest === digest;
      } catch { /* Preserve the damaged copy for inspection. */ }
      if (!healthy) fs.renameSync(target, path.join(root, "damaged-" + randomUUID()));
    }
    if (!fs.existsSync(target)) {
      const stage = fs.mkdtempSync(path.join(root, "stage-"));
      try {
        for (const [name, bytes] of pack.files) {
          const file = path.join(stage, name);
          fs.mkdirSync(path.dirname(file), { recursive: true });
          fs.writeFileSync(file, bytes, { flag: "wx", mode: 0o600 });
        }
        fs.renameSync(stage, target);
      } finally {
        fs.rmSync(stage, { recursive: true, force: true });
      }
    }
    check(snapshot(target, m.id, { isBuiltin: false }).digest === digest, t("skill.copy"));
    sqlite.transaction(() => {
      const json = JSON.stringify(m);
      skillRepository.upsertSkill(m.id, m.name, m.version, m.description, target, json);
      if (old?.digest) {
        sqlite.run("UPDATE skill_versions SET installed_at=? WHERE skill_id=? AND digest=?", [
          Date.now(),
          m.id,
          old.digest,
        ]);
      }
      sqlite.run("INSERT OR REPLACE INTO skill_versions VALUES (?,?,?,?,?,?)", [
        m.id,
        digest,
        m.version,
        target,
        json,
        Date.now(),
      ]);
      sqlite.run("INSERT OR IGNORE INTO skill_imports VALUES (?)", [origin]);
      sqlite.run(
        `UPDATE skills SET source='managed',origin=?,digest=?,enabled=?,auto=?,issue=?,revision=revision+1 WHERE id=?`,
        [origin, digest, Number(enabled), old?.auto ?? 0, issue, m.id],
      );
    })();
    if (!enabled) this.onRevoke(m.id);
    this.collect();
    return m.id;
  }
  rollback(id: string, digest: string, revision: number) {
    const row = this.require(id, revision);
    const v = versions(id).find((v) => v.digest === digest);
    check(row.source === "managed" && v && issueKey(row.issue) !== "skill.conflict", t("skill.rollback"));
    const pack = snapshot(v.path, id, { isBuiltin: false });
    check(pack.digest === digest && !pack.blockers.length, t("skill.dependencies"));
    const m = pack.metadata;
    sqlite.run(
      "UPDATE skills SET digest=?,name=?,description=?,version=?,path=?,metadata_json=?,issue=NULL,revision=revision+1 WHERE id=?",
      [digest, m.name, m.description, m.version, v.path, JSON.stringify(m), id],
    );
  }
  uninstall(id: string, revision: number) {
    const row = this.require(id, revision);
    check(row.source === "managed", t("skill.uninstall"));
    sqlite.transaction(() => {
      sqlite.run("DELETE FROM skills WHERE id=?", [id]);
      sqlite.run("DELETE FROM skill_versions WHERE skill_id=?", [id]);
    })();
    this.onRevoke(id);
    this.collect();
  }
  private collect() {
    const keep = new Set(this.pins.keys());
    for (const row of rows()) {
      let previous = false;
      for (const version of versions(row.id)) {
        if (version.digest !== row.digest && !keep.has(version.path)) {
          if (previous) {
            sqlite.run("DELETE FROM skill_versions WHERE skill_id=? AND digest=?", [row.id, version.digest]);
            continue;
          }
          previous = true;
        }
        keep.add(version.path);
      }
    }
    if (!fs.existsSync(root) || !fs.lstatSync(root).isDirectory()) return;
    for (const name of fs.readdirSync(root)) {
      const dir = path.join(root, name);
      if (/^(?:[a-f0-9]{64}|stage-[a-zA-Z0-9]{6})$/.test(name) && !keep.has(dir)) {
        fs.rmSync(dir, { recursive: true, force: true });
      }
    }
  }
}
export const skillRegistry = new SkillRegistry();
