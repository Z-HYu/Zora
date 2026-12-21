import { managementTool } from "./selfManagement";
import { PREVIEW, DELETE, STATUS } from "../skills/selfManagementIntent";
import type { Tool } from "./types";
import { FileReadTool } from "./fileRead";
import { FileWriteTool } from "./fileWrite";
import { ImageGenerateTool } from "./imageGenerate";
import { MemoryDeleteTool, MemorySearchTool, MemoryWriteTool } from "./memoryTools";
import { ScreenCaptureTool } from "./screenCapture";
import { ShellRunTool } from "./shellRun";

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
    this.register(managementTool(STATUS, "Local Zora status and counts", "low"));
    this.register(managementTool(PREVIEW, "Count inactive conversations before a local cutoff", "low"));
    this.register(managementTool(DELETE, "Permanently delete only reviewed inactive conversations", "high"));
  }

  static getInstance(): ToolRegistry {
    if (!ToolRegistry.instance) {
      ToolRegistry.instance = new ToolRegistry();
    }
    return ToolRegistry.instance;
  }

  register(tool: Tool) {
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
