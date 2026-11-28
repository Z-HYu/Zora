export interface Tool {
  name: string;
  description: string;
  inputSchema: any; // JSON Schema declaration of tool parameters
  risk: "low" | "medium" | "high";
  execute(input: any, signal?: AbortSignal): Promise<any>;
}

export function abortedError(): Error {
  return Object.assign(new Error("Tool aborted"), { aborted: true });
}

export function throwIfAborted(signal?: AbortSignal): void {
  if (signal?.aborted) throw abortedError();
}
