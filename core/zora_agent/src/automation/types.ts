/** Cross-platform desktop automation. Click/type stay out of P3. */

export class UnsupportedAutomationError extends Error {
  readonly code = "UNSUPPORTED";

  constructor(
    readonly tool: string,
    readonly platform: string
  ) {
    super(`${tool} is not supported on ${platform}`);
    this.name = "UnsupportedAutomationError";
  }
}

export interface ScreenCaptureInput {
  displayId?: string;
}

export interface ScreenCaptureResult {
  ok: true;
  path: string;
  mime: "image/png";
  bytes: number;
}

export interface AutomationAdapter {
  readonly platform: string;
  captureScreen(input?: ScreenCaptureInput): Promise<ScreenCaptureResult>;
}
