import { t } from '../i18n/locale';
import {
  getAutomationAdapter,
  UnsupportedAutomationError,
  type AutomationAdapter,
} from '../automation';
import { throwIfAborted, type Tool } from './types';

export class ScreenCaptureTool implements Tool {
  name = 'screen_capture';
  get description() { return t('tool.screen.capture'); }
  risk = 'medium' as const;
  get inputSchema() {
    return {
      type: 'object',
      properties: {
        displayId: {
          type: 'string',
          description: t('argument.screen'),
        },
      },
    };
  }

  constructor(private adapter: AutomationAdapter = getAutomationAdapter()) {}

  async execute(
    input: { displayId?: string } = {},
    signal?: AbortSignal,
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
          error: err.message,
        };
      }
      throw err;
    }
  }
}
