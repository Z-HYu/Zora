import {
  getAutomationAdapter,
  UnsupportedAutomationError,
  type AutomationAdapter
} from "../automation";
import { throwIfAborted, type Tool } from "./types";

export class ScreenCaptureTool implements Tool {
  name = "screen.capture";
  description =
    "Capture the current desktop screen to a PNG. Requires approval when the run is remote or privacy is not local-only.";
  risk = "medium" as const;
  inputSchema = {
    type: "object",
    properties: {
      displayId: {
        type: "string",
        description: "Optional display identifier. Default is the main screen."
      }
    }
  };

  constructor(private adapter: AutomationAdapter = getAutomationAdapter()) {}

  async execute(
    input: { displayId?: string } = {},
    signal?: AbortSignal
  ): Promise<unknown> {
    throwIfAborted(signal);
    try {
      return await this.adapter.captureScreen(input);
    } catch (err) {
      if (err instanceof UnsupportedAutomationError) {
        return {
          ok: false,
          unsupported: true,
          platform: err.platform,
          error: err.message
        };
      }
      throw err;
    }
  }
}
