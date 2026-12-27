import { withLocale } from "../src/i18n/locale";
import { afterEach, describe, expect, test } from "bun:test";
import fs from "fs";
import os from "os";
import path from "path";
import {
  createAutomationAdapter,
  LinuxAutomationAdapter,
  setAutomationAdapter,
  UnsupportedAutomationError,
  type AutomationAdapter,
  type ScreenCaptureResult
} from "../src/automation";
import { policyEngine } from "../src/policies/engine";
import { ScreenCaptureTool } from "../src/tools/screenCapture";
import { toolRegistry } from "../src/tools/registry";

function fakeAdapter(result?: Partial<ScreenCaptureResult>): AutomationAdapter {
  return {
    platform: "test",
    async captureScreen() {
      return {
        ok: true,
        path: result?.path ?? "/tmp/fake.png",
        mime: "image/png",
        bytes: result?.bytes ?? 128
      };
    }
  };
}

describe("automation adapters", () => {
  afterEach(() => {
    setAutomationAdapter(null);
  });

  test("createAutomationAdapter picks platform implementations", () => {
    expect(createAutomationAdapter("darwin").platform).toBe("darwin");
    expect(createAutomationAdapter("win32").platform).toBe("win32");
    expect(createAutomationAdapter("linux").platform).toBe("linux");
  });

  test("linux adapter is unsupported", async () => {
    const linux = new LinuxAutomationAdapter();
    await expect(linux.captureScreen()).rejects.toBeInstanceOf(
      UnsupportedAutomationError
    );
  });

  test("screen.capture tool is registered as medium risk", () => {
    const tool = toolRegistry.getTool("screen.capture");
    expect(tool).toBeDefined();
    expect(tool!.risk).toBe("medium");
  });

  test("screen.capture tool returns adapter result", async () => {
    const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "zora-cap-"));
    const file = path.join(tmp, "shot.png");
    fs.writeFileSync(file, "png");
    const tool = new ScreenCaptureTool(fakeAdapter({ path: file, bytes: 3 }));
    const res = (await tool.execute({})) as ScreenCaptureResult;
    expect(res.ok).toBe(true);
    expect(res.path).toBe(file);
    expect(res.mime).toBe("image/png");
    fs.rmSync(tmp, { recursive: true, force: true });
  });

  test("screen.capture tool reports unsupported instead of throwing", async () => {
    const tool = new ScreenCaptureTool(new LinuxAutomationAdapter());
    const res = (await tool.execute({})) as {
      ok: false;
      unsupported: true;
      platform: string;
    };
    expect(res.ok).toBe(false);
    expect(res.unsupported).toBe(true);
    expect(res.platform).toBe("linux");
    await expect(withLocale("en", () => tool.execute({}))).resolves.toMatchObject({
      error: "screen.capture is not supported on linux."
    });
    await expect(withLocale("zh", () => tool.execute({}))).resolves.toMatchObject({
      error: "screen.capture 暂不支持 linux。"
    });
  });

  test("policy: local medium capture is auto-approved; remote requires approval", () => {
    expect(
      policyEngine.evaluate("screen.capture", "medium", "local_only")
    ).toBe("approved");
    expect(
      policyEngine.evaluate("screen.capture", "medium", "local_only", {
        remote: true
      })
    ).toBe("requires_approval");
    expect(
      policyEngine.evaluate("screen.capture", "medium", "allow_cloud")
    ).toBe("requires_approval");
  });
});
