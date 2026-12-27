import {
  UnsupportedAutomationError,
  type AutomationAdapter,
  type ScreenCaptureInput,
  type ScreenCaptureResult
} from "./types";

export class LinuxAutomationAdapter implements AutomationAdapter {
  readonly platform = "linux";

  async captureScreen(_input?: ScreenCaptureInput): Promise<ScreenCaptureResult> {
    throw new UnsupportedAutomationError("screen.capture", this.platform);
  }
}
