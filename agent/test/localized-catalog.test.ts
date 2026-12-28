import { beforeAll, expect, test } from "bun:test";
import { toolSurface, toolUpdate } from "../src/events/surfaces";
import { withLocale } from "../src/i18n/locale";
import { modelProperties, validateParameters } from "../src/models/registry";
import { modelRouter } from "../src/models/router";
import { skillRegistry } from "../src/skills/registry";
import { SELF_MANAGEMENT } from "../src/skills/selfManagementIntent";
import { toolRegistry } from "../src/tools/registry";

beforeAll(() => { skillRegistry.scan(); });

test("catalogs render labels per request without changing skill identity, revisions or verified files", () => {
  const read = () => {
    const item = skillRegistry.getSkill(SELF_MANAGEMENT)!;
    return {
      name: item.metadata.name, description: item.metadata.description,
      revision: item.revision, digest: skillRegistry.load(SELF_MANAGEMENT).digest,
      id: item.metadata.id, instructions: skillRegistry.detail(SELF_MANAGEMENT).instructions,
    };
  };
  const en = withLocale("en", read);
  const zh = withLocale("zh", read);
  expect(en.name).toBe("Zora Self-Management");
  expect(zh.name).toBe("Zora 自管理");
  expect(en.description).toContain("count or clear local conversations");
  expect(zh.description).toContain("清理本机历史对话");
  expect({ ...en, name: zh.name, description: zh.description }).toEqual(zh);
  expect(withLocale("en", read)).toEqual(en);
});

test("model schemas, tool descriptions and surface states do not cache another client's language", () => {
  const tool = toolRegistry.getTool("file_read")!;
  const read = () => ({
    schema: modelProperties({ endpoint: "https://example.invalid", modelId: "gpt-image-1", provider: "openai", purpose: "image_generation" }),
    mock: modelRouter.getBackendMetadataList().find(row => row.id === "mock-backend")?.name,
    tool: tool.description,
    input: tool.inputSchema,
    activity: toolSurface("call", tool.name).content.a2ui_operations[0].createSurface.dataModel.tool,
    status: toolUpdate("call", "denied").patch[0]!.value,
  });
  const en = withLocale("en", read);
  const zh = withLocale("zh", read);
  expect(en).toMatchObject({
    mock: "Mock Local Model", status: "Denied", activity: { name: "file_read", status: "Running" },
    schema: { count: { title: "Image count" }, size: { title: "Image size" } },
  });
  expect(zh).toMatchObject({
    mock: "本地模拟模型", status: "已拒绝", activity: { name: "file_read", status: "正在执行" },
    schema: { count: { title: "生成数量" }, size: { title: "图片尺寸" } },
  });
  expect(en.tool).toContain("Read the contents");
  expect(zh.tool).toContain("读取");
  expect(en.input.properties.path.description).toContain("relative path");
  expect(zh.input.properties.path.description).toContain("相对路径");
  expect(en.input.required).toEqual(zh.input.required);
  expect(en.schema["size"]?.enum).toEqual(zh.schema["size"]?.enum);
  expect(() => withLocale("en", () => validateParameters(zh.schema, { count: -1 }))).toThrow("integer between");
  expect(() => withLocale("zh", () => validateParameters(en.schema, { count: -1 }))).toThrow("整数");
});
