import fs from "fs";
import path from "path";
import { zoraPaths } from "../host";
import type {
  AutomationAdapter,
  ScreenCaptureInput,
  ScreenCaptureResult
} from "./types";

/** macOS `screencapture`. Needs Screen Recording permission on a real desktop. */
export class MacosAutomationAdapter implements AutomationAdapter {
  readonly platform = "darwin";

  constructor(private outputDir = path.join(zoraPaths.cache, "captures")) {}

  async captureScreen(_input?: ScreenCaptureInput): Promise<ScreenCaptureResult> {
    fs.mkdirSync(this.outputDir, { recursive: true });
    const outfile = path.join(this.outputDir, `capture_${Date.now()}.png`);
    const proc = Bun.spawn({
      cmd: ["screencapture", "-x", "-t", "png", outfile],
      stdout: "pipe",
      stderr: "pipe"
    });
    const stderr = await new Response(proc.stderr).text();
    const exitCode = await proc.exited;
    if (exitCode !== 0 || !fs.existsSync(outfile)) {
      throw new Error(
        `screencapture failed (exit ${exitCode}). Grant Screen Recording permission. ${stderr.trim()}`
      );
    }
    const bytes = fs.statSync(outfile).size;
    if (bytes < 32) {
      throw new Error("screencapture wrote an empty image");
    }
    return { ok: true, path: outfile, mime: "image/png", bytes };
  }
}
