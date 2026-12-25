import { afterEach, beforeEach, expect, spyOn, test } from "bun:test";
import fs from "node:fs";
import path from "node:path";
import { zoraPaths } from "../src/host";
import { sqlite } from "../src/database/db";
import { SkillRegistry, skillRegistry as registry } from "../src/skills/registry";
import { skillMatcher } from "../src/skills/matcher";
import { skillCommand } from "../src/skills/commands";
import { identifySocket, noteSocketClose } from "../src/devices/presence";
import { AgentRunner } from "../src/agent/runner";
import { EventBus } from "../src/agent/events";
import { modelRouter } from "../src/models/router";
import type { ModelRequest, ModelStreamEvent } from "../src/models/types";
import type { ZoraEvent } from "../src/events/protocol";
import { toolRegistry } from "../src/tools/registry";

const owner = {};
const folders: string[] = [];
let counter = 0;
function folder(id: string) {
  const root = fs.mkdtempSync(path.join(zoraPaths.userHome, "packs-"));
  folders.push(root);
  const dir = path.join(root, id);
  fs.mkdirSync(dir);
  return dir;
}
function markdown(dir: string, text: string, extra = "") {
  fs.writeFileSync(
    path.join(dir, "SKILL.md"),
    "---\nname: " + path.basename(dir) +
      "\ndescription: 会议纪要\n" + extra + "---\n" + text,
  );
}
function native(id: string, tools: string[] = [], trigger = "运行专用任务") {
  const dir = folder(id);
  const lines = [
    "---",
    "name: " + id,
    "description: Test",
    "compatibility: macos, linux, windows",
    ...(tools.length ? ["allowed-tools: " + tools.join(" ")] : []),
    "metadata:",
    '  version: "1.0.0"',
    "  triggers: " + JSON.stringify(trigger),
    "---",
    "Use the test workflow.",
  ];
  fs.writeFileSync(path.join(dir, "SKILL.md"), lines.join("\n"));
  return dir;
}
function install(dir: string) {
  const preview = registry.preview(dir, owner);
  registry.commit(preview.token, owner, true);
  return preview;
}
beforeEach(() => {
  identifySocket(owner, { kind: "local_ui" });
  registry.scan();
});
afterEach(() => {
  registry.discard(owner);
  noteSocketClose(owner);
  for (const s of registry.getSkills()) {
    if (s.source === "managed" && s.metadata.id.startsWith("qa-")) {
      registry.uninstall(s.metadata.id, s.revision);
    }
  }
  for (const dir of folders.splice(0)) fs.rmSync(dir, { recursive: true, force: true });
});
test("card permissions reflect host tools and never expose instructions", () => {
  install(native("qa-reader", ["file.read"]));
  install(native("qa-terminal", ["shell.run"]));
  const result = skillCommand(owner, "skill.list", {}, "card-list", () => {});
  const list = (result.payload as Record<string, unknown>)["skills"] as Array<Record<string, unknown>>;
  const profiles = Object.fromEntries(list.map(row => [row["id"], row["permission_profile"]]));
  expect(profiles).toMatchObject({
    "zora-self-management": "delete_approval", "file-organizer": "none",
    "qa-reader": "read_only", "qa-terminal": "high",
  });
  expect(list.every(row => !("instructions" in row) && !("tools" in row))).toBe(true);
});

test("preview pins bytes and owner, default off, duplicate commit, restart, rollback and removal", () => {
  const dir = folder("qa-notes");
  markdown(dir, "one");
  const cmd = (type: string, payload: object, id = String(counter++)) =>
    skillCommand(owner, "skill." + type, payload, id, () => {}).payload as Record<string, any>;
  const preview = cmd("import.preview", { path: dir });
  const token = preview["token"];
  expect(token).toBeString();
  expect(() => registry.commit(token, {}, true)).toThrow();
  markdown(dir, "two");
  const result = cmd("import.commit", { token }, "commit-once");
  expect(cmd("import.commit", { token }, "commit-once")).toEqual(result);
  const id = "qa-notes";
  expect(registry.getSkill(id)?.enabled).toBe(false);
  expect(cmd("list", {})["skills"].find((s: any) => s.id === id)).not.toHaveProperty("instructions");
  expect(cmd("detail", { id })["instructions"]).toBe("one");
  const newer = install(dir);
  const restarted = new SkillRegistry();
  restarted.scan();
  expect(restarted.load(id).instructions).toBe("two");
  expect(restarted.detail(id).versions).toHaveLength(2);
  const revision = restarted.require(id).revision;
  restarted.rollback(id, preview["digest"], revision);
  expect(restarted.load(id).instructions).toBe("one");
  expect(() => restarted.rollback(id, newer.digest, revision)).toThrow();
  expect(() => restarted.rollback(id, "bad", revision + 1)).toThrow();
  expect(restarted.load(id).instructions).toBe("one");
  restarted.uninstall(id, restarted.require(id).revision);
  expect(fs.readFileSync(path.join(dir, "SKILL.md"), "utf8")).toContain("two");
  restarted.scan();
  expect(restarted.getSkill(id)).toBeNull();
});

test("reject unsafe, invalid, conflicting, incompatible and remote imports", () => {
  const dir = folder("qa-untrusted");
  markdown(dir, "one", "allowed-tools: Bash(git:*)\n");
  const preview = registry.preview(dir, owner);
  expect(preview.blockers.length).toBeGreaterThan(0);
  expect(() => registry.commit(preview.token, owner, true)).toThrow();

  const selfMgmtAttempt = folder("qa-self-spoof");
  markdown(selfMgmtAttempt, "spoof", "allowed-tools: zora.history.delete\n");
  const spoofPreview = registry.preview(selfMgmtAttempt, owner);
  expect(spoofPreview.blockers.some((b) => b.includes("仅内置自管理技能可使用"))).toBe(true);
  expect(() => registry.commit(spoofPreview.token, owner, true)).toThrow();

  const noHeader = folder("qa-no-header");
  fs.writeFileSync(path.join(noHeader, "SKILL.md"), "# No frontmatter");
  expect(() => registry.preview(noHeader, owner)).toThrow();

  const legacyOnly = folder("qa-legacy-json");
  fs.writeFileSync(path.join(legacyOnly, "skill.json"), "{}");
  fs.writeFileSync(path.join(legacyOnly, "SKILL.md"), "no yaml header");
  expect(() => registry.preview(legacyOnly, owner)).toThrow();

  const mismatch = folder("qa-mismatch");
  fs.writeFileSync(
    path.join(mismatch, "SKILL.md"),
    "---\nname: other-id\ndescription: mismatch\n---\nbody",
  );
  expect(() => registry.preview(mismatch, owner)).toThrow();

  markdown(dir, "one");
  fs.symlinkSync(path.join(dir, "SKILL.md"), path.join(dir, "alias"));
  expect(() => registry.preview(dir, owner)).toThrow();

  const conflict = native("file-organizer");
  expect(() => registry.preview(conflict, owner)).toThrow();
  expect(skillCommand({}, "skill.import.preview", { path: dir }, "remote", () => {}).type).toBe(
    "skill.error",
  );
});
test("manual only, matching ties and hidden execution requests", () => {
  expect(skillMatcher.match("整理")).toBeNull();
  for (const id of ["qa-first", "qa-second"]) {
    install(native(id, ["shell.run"]));
    expect(registry.getSkill(id)?.auto).toBe(false);
    registry.configure(id, true, registry.require(id).revision);
  }
  expect(skillMatcher.match("运行专用任务")).toBeNull();
  expect(skillMatcher.preview("运行专用任务").candidates).toHaveLength(2);
  expect(skillMatcher.preview("你能运行专用任务吗").candidates).toHaveLength(0);
  expect(skillMatcher.preview("不要运行专用任务").candidates).toHaveLength(0);
  registry.toggleSkill("qa-first", false);
  expect(skillMatcher.match("运行专用任务")?.skillId).toBe("qa-second");
});

async function scripted(
  responses: ModelStreamEvent[],
  fn: (runner: AgentRunner, requests: ModelRequest[], seen: ZoraEvent[]) => Promise<void>,
) {
  const requests: ModelRequest[] = [];
  const seen: ZoraEvent[] = [];
  const events = new EventBus();
  events.subscribe((e) => {
    seen.push(e);
  });
  const spy = spyOn(modelRouter, "getBackend").mockReturnValue({
    type: "mock",
    id: "mock-backend",
    name: "mock",
    async *generateStream(req) {
      requests.push(req);
      yield responses.shift() ?? { done: true, text: "done" };
    },
  });
  try {
    await fn(new AgentRunner({ events }), requests, seen);
  } finally {
    spy.mockRestore();
  }
}
test("pure text instructions are lower priority, do not leak to next turn, reject forged tool calls", async () => {
  const dir = folder("qa-pure");
  markdown(dir, "QA_PRIVATE_RULE");
  const pack = install(dir);
  await scripted([{ done: true, text: "ok" }, { done: true, text: "other" }, {
    done: true,
    toolCall: { name: "shell.run", arguments: { command: "echo blocked" } },
  }], async (runner, requests, seen) => {
    const create = (text: string, threadId?: string, off = false) =>
      runner.createRun({
        threadId,
        modelId: "mock-backend",
        input: [{ type: "text", text }],
        skillSelection: off ? { mode: "off" } : { mode: "explicit", id: pack.id },
      });
    const state = create("请整理会议纪要");
    await runner.startRun(state.id);
    expect(state.status).toBe("completed");
    expect(requests[0]?.policy?.toolNames).toEqual([]);
    expect(JSON.stringify(requests[0]?.messages[0])).not.toContain("QA_PRIVATE_RULE");
    expect(JSON.stringify(requests[0]?.messages)).toContain("QA_PRIVATE_RULE");
    expect(seen.filter((e) => e.type.startsWith("skill.")).map((e) => e.type)).toEqual([
      "skill.matched",
      "skill.loaded",
      "skill.activated",
      "skill.completed",
    ]);
    expect(JSON.stringify(seen)).not.toContain("QA_PRIVATE_RULE");
    expect(seen.findIndex((e) => e.type === "run.started")).toBeLessThan(
      seen.findIndex((e) => e.type === "skill.activated"),
    );
    await runner.startRun(create("整理文件", state.threadId, true).id);
    expect(JSON.stringify(requests[1]?.messages)).not.toContain("QA_PRIVATE_RULE");
    const blocked = create("run echo blocked", state.threadId);
    await runner.startRun(blocked.id);
    expect(blocked.status).toBe("failed");
    expect(blocked.counters.toolCalls).toBe(0);
    expect(state.status).toBe("completed");
    const record = sqlite.query(
      "SELECT digest,trace_id,version,selection FROM skill_activations WHERE run_id=?",
    ).get(state.id);
    expect(record).toMatchObject({ digest: pack.digest, selection: "explicit", version: pack.version });
  });
});
test("an update pins the previous version during approval and disabling cancels it once", async () => {
  const dir = native("qa-approval", ["shell.run"]);
  const pack = install(dir);
  const spy = spyOn(toolRegistry.getTool("shell.run")!, "execute").mockResolvedValue({});
  try {
    await scripted(
      [{ done: true, toolCall: { name: "shell.run", arguments: { command: "echo check" } } }],
      async (runner, _, seen) => {
        const state = runner.createRun({
          input: [{ type: "text", text: "run echo check" }],
          modelId: "mock-backend",
          skillSelection: { mode: "explicit", id: pack.id },
        });
        await runner.startRun(state.id);
        expect(state.status).toBe("waiting_for_approval");
        const approval = state.pendingApprovalId!;
        markdown(dir, "updated", "allowed-tools: shell.run\n");
        install(dir);
        expect(state.skill?.digest).toBe(pack.digest);
        expect(registry.valid(state.skill!)).toBe(true);
        registry.toggleSkill(pack.id, false);
        expect(state.status).toBe("cancelled");
        await expect(runner.resolveApproval(approval, "approved")).rejects.toThrow();
        expect(spy).not.toHaveBeenCalled();
        expect(seen.filter((e) => e.type === "skill.completed")).toHaveLength(1);
      },
    );
  } finally {
    spy.mockRestore();
  }
});

test("legacy users confirm migration, preserving preferences and source after uninstall", () => {
  const id = "qa-legacy";
  const dir = path.join(zoraPaths.skills, id);
  fs.cpSync(native(id), dir, { recursive: true });
  folders.push(dir);
  registry.scan();
  expect(registry.getSkill(id)?.issue).toContain("迁移");
  expect(() => registry.load(id)).toThrow();
  registry.configure(id, false, registry.require(id).revision);
  install(dir);
  expect(registry.getSkill(id)?.auto).toBe(false);
  registry.uninstall(id, registry.require(id).revision);
  registry.scan();
  expect(registry.getSkill(id)).toBeNull();
  expect(fs.existsSync(path.join(dir, "SKILL.md"))).toBe(true);
});

test("missing and modified entries are blocked, originals repair damaged copies", () => {
  const id = "qa-repair";
  const dir = native(id);
  install(dir);
  const target = path.join(registry.require(id).path, "SKILL.md");
  fs.writeFileSync(target, "changed after import");
  expect(() => registry.load(id)).toThrow();
  expect(registry.detail(id).issue).toBeTruthy();
  install(dir);
  expect(registry.load(id).instructions).toBe("Use the test workflow.");
  fs.unlinkSync(target);
  registry.scan();
  expect(registry.getSkill(id)?.issue).toBeTruthy();
  expect(() => registry.load(id)).toThrow();
});

test("stale preview cannot overwrite a changed record and a failed version switch retains the old pack", () => {
  const id = "qa-update";
  const dir = native(id);
  const original = install(dir);
  markdown(dir, "new instructions");
  const preview = registry.preview(dir, owner);
  registry.toggleSkill(id, false);
  expect(() => registry.commit(preview.token, owner, true)).toThrow();
  registry.toggleSkill(id, true);
  sqlite.run(
    "CREATE TEMP TRIGGER fail_version BEFORE INSERT ON skill_versions BEGIN SELECT RAISE(ABORT,'test rollback'); END",
  );
  try {
    expect(() => install(dir)).toThrow();
  } finally {
    sqlite.run("DROP TRIGGER fail_version");
  }
  registry.scan();
  expect(registry.load(id).digest).toBe(original.digest);
  expect(registry.detail(id).versions).toHaveLength(1);
});

test("approval denial removes all skill tools, including alternative calls", async () => {
  const pack = install(native("qa-denied", ["shell.run", "file.read"]));
  await scripted([{ done: true, toolCall: { name: "shell.run", arguments: { command: "echo stop" } } }, {
    done: true,
    toolCall: { name: "file.read", arguments: { path: "other" } },
  }], async (runner, requests) => {
    const state = runner.createRun({
      input: [{ type: "text", text: "执行命令然后读取文件" }],
      modelId: "mock-backend",
      skillSelection: { mode: "explicit", id: pack.id },
    });
    await runner.startRun(state.id);
    expect(state.status).toBe("waiting_for_approval");
    await runner.resolveApproval(state.pendingApprovalId!, "denied");
    expect(requests[1]?.policy?.toolNames).toEqual([]);
    expect(state.counters.toolCalls).toBe(1);
    expect(state.status).toBe("failed");
  });
});
