export interface PluginContext {
  workspaceId: string;
  pluginId: string;
  actions: string[];
}
export type TaskEvent = { taskId: string; seq: number } & (
  | { type: "agent.delta"; text: string }
  | { type: "agent.completed" | "agent.cancelled" }
  | { type: "agent.failed"; code: string }
);

export interface ZoraPluginSDK {
  ready: Promise<PluginContext>;
  workspace: { getContext(): Promise<PluginContext> };
  agent: {
    startTask(task: {
      actionId: "translation.translate_selection";
      input: {
        text: string;
        target_language: "中文" | "英语" | "日语" | "韩语" | "法语" | "德语" | "西班牙语";
      };
    }): Promise<{ taskId: string }>;
    cancel(taskId: string): Promise<{ cancelled: true }>;
    subscribe(listener: (event: TaskEvent) => void): () => void;
  };
}

declare global {
  interface Window { readonly zora: ZoraPluginSDK }
  const zora: ZoraPluginSDK;
}
