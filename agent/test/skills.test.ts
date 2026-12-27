import { expect, test, beforeAll } from "bun:test";
import { skillRegistry } from "../src/skills/registry";
import { previewSkillTriggers } from "../src/skills/matcher";

beforeAll(async () => {
  // Scan to initialize
  await skillRegistry.scan();
});

test("scans and registers skills in SQLite", () => {
  const list = skillRegistry.getSkills();
  expect(list.length).toBeGreaterThan(0);
  
  const organizer = list.find(s => s.metadata.id === "file-organizer");
  expect(organizer).toBeDefined();
  expect(organizer!.metadata.name).toBe("文件整理");
  expect(organizer).not.toHaveProperty("instructions");
  expect(skillRegistry.load("file-organizer").instructions).toContain("Infer Target Directory");
});

test("previews literal trigger words in the local skill catalog", () => {
  const match = previewSkillTriggers("帮我整理文件吧").match;
  expect(match).not.toBeNull();
  expect(match!.skillId).toBe("file-organizer");
  expect(match!.score).toBeGreaterThanOrEqual(0.5);

  const perfectMatch = previewSkillTriggers("整理文件").match;
  expect(perfectMatch).not.toBeNull();
  expect(perfectMatch!.score).toBe(1.0);

  const noMatch = previewSkillTriggers("测试一个不存在的意图").match;
  expect(noMatch).toBeNull();
});

test("enables and disables skills correctly", () => {
  // Disable skill
  skillRegistry.toggleSkill("file-organizer", false);
  
  const skillObj = skillRegistry.getSkill("file-organizer");
  expect(skillObj!.enabled).toBe(false);
  
  // Disabled skill should not be matched
  const matchAfterDisable = previewSkillTriggers("整理文件").match;
  expect(matchAfterDisable).toBeNull();

  // Re-enable
  skillRegistry.toggleSkill("file-organizer", true);
  expect(skillRegistry.getSkill("file-organizer")!.enabled).toBe(true);

  const matchAfterReenable = previewSkillTriggers("整理文件").match;
  expect(matchAfterReenable).not.toBeNull();
});
