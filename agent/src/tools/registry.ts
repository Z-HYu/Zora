import { t } from '../i18n/locale';
import { managementTool } from './selfManagement';
import { PREVIEW, DELETE, STATUS } from '../skills/selfManagementIntent';
import type { Tool } from './types';
import { FileReadTool } from './fileRead';
import { FileWriteTool } from './fileWrite';
import { ImageGenerateTool } from './imageGenerate';
import { MemoryDeleteTool, MemorySearchTool, MemoryWriteTool } from './memoryTools';
import { ScreenCaptureTool } from './screenCapture';
import { ShellRunTool } from './shellRun';
import { isToolName } from './tool-name';

export class ToolRegistry {
  private static instance: ToolRegistry;
  private toolsMap = new Map<string, Tool>();

  private constructor() {
    this.register(new FileReadTool());
    this.register(new FileWriteTool());
    this.register(new ShellRunTool());
    this.register(new ScreenCaptureTool());
    this.register(new ImageGenerateTool());
    this.register(new MemorySearchTool());
    this.register(new MemoryWriteTool());
    this.register(new MemoryDeleteTool());
    this.register(managementTool(STATUS, () => t('tool.zora.status'), 'low'));
    this.register(managementTool(PREVIEW, () => t('tool.zora.history.preview'), 'low'));
    this.register(managementTool(DELETE, () => t('tool.zora.history.delete'), 'high'));
  }

  static getInstance(): ToolRegistry {
    if (!ToolRegistry.instance) {
      ToolRegistry.instance = new ToolRegistry();
    }
    return ToolRegistry.instance;
  }

  register(tool: Tool) {
    if (!isToolName(tool.name)) {
      throw new Error(`Invalid tool name: ${tool.name}. Use snake_case.`);
    }
    this.toolsMap.set(tool.name, tool);
  }

  getTool(name: string): Tool | undefined {
    return this.toolsMap.get(name);
  }

  listTools(): Tool[] {
    return Array.from(this.toolsMap.values());
  }
}

export const toolRegistry = ToolRegistry.getInstance();
export type { Tool };
