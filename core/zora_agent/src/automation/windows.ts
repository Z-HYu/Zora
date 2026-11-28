import fs from "fs";
import path from "path";
import { zoraPaths } from "../host";
import type {
  AutomationAdapter,
  ScreenCaptureInput,
  ScreenCaptureResult
} from "./types";

/**
 * Primary-monitor screenshot via System.Windows.Forms.
 * No extra native deps; fails clearly in a headless session.
 */
export class WindowsAutomationAdapter implements AutomationAdapter {
  readonly platform = "win32";

  constructor(private outputDir = path.join(zoraPaths.cache, "captures")) {}

  async captureScreen(_input?: ScreenCaptureInput): Promise<ScreenCaptureResult> {
    fs.mkdirSync(this.outputDir, { recursive: true });
    const outfile = path.join(this.outputDir, `capture_${Date.now()}.png`);
    const script = `
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$bounds = [System.Windows.Forms.SystemInformation]::VirtualScreen
$bmp = New-Object System.Drawing.Bitmap $bounds.Width, $bounds.Height
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($bounds.Left, $bounds.Top, 0, 0, $bmp.Size)
$bmp.Save(${JSON.stringify(outfile)}, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose()
$bmp.Dispose()
`.trim();

    const proc = Bun.spawn({
      cmd: [
        "powershell.exe",
        "-NoProfile",
        "-NonInteractive",
        "-ExecutionPolicy",
        "Bypass",
        "-Command",
        script
      ],
      stdout: "pipe",
      stderr: "pipe"
    });
    const stderr = await new Response(proc.stderr).text();
    const exitCode = await proc.exited;
    if (exitCode !== 0 || !fs.existsSync(outfile)) {
      throw new Error(
        `Windows screen capture failed (exit ${exitCode}). ${stderr.trim()}`
      );
    }
    const bytes = fs.statSync(outfile).size;
    return { ok: true, path: outfile, mime: "image/png", bytes };
  }
}
