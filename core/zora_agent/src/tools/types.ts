export interface Tool {
  name: string;
  description: string;
  inputSchema: any; // JSON Schema declaration of tool parameters
  risk: "low" | "medium" | "high";
  execute(input: any): Promise<any>;
}
