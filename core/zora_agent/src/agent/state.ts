import type { ContentPart, PrivacyMode } from "../events/protocol";
import type { CompactionSummary } from "./compactor";

export type RunStatus =
  | "pending"
  | "running"
  | "waiting_for_approval"
  | "waiting_for_user_input"
  | "paused"
  | "completed"
  | "failed"
  | "cancelled";

export type RiskLevel = "low" | "medium" | "high";

export type AgentMessageRole = "system" | "user" | "assistant" | "tool";

export type ToolMessageStatus = "completed" | "failed" | "denied";

export interface MessageAttachment {
  kind: "image" | "file";
  name: string;
  path?: string;
  uri?: string;
  mime?: string;
  size?: number;
}

export interface AgentMessage {
  id: string;
  role: AgentMessageRole;
  content: string;
  attachments?: MessageAttachment[];
  directImage?: boolean;
  toolCallId?: string;
  toolName?: string;
  toolStatus?: ToolMessageStatus;
  createdAt: number;
}

export type ObservationKind =
  | "tool_result"
  | "tool_denied"
  | "tool_failed"
  | "user_denied"
  | "budget"
  | "error";

export interface Observation {
  id: string;
  kind: ObservationKind;
  toolCallId?: string;
  toolName?: string;
  summary: string;
  data?: unknown;
  createdAt: number;
}

export interface RunBudgets {
  maxSteps: number;
  maxToolCalls: number;
  maxRuntimeMs: number;
  maxModelCalls: number;
  toolTimeoutMs: number;
}

export interface RunCounters {
  steps: number;
  toolCalls: number;
  modelCalls: number;
  startedAt: number;
}

export interface ToolCallRequest {
  id: string;
  runId: string;
  toolName: string;
  input: unknown;
  skillId?: string;
  riskHint?: RiskLevel;
  createdAt: number;
}

export interface RunState {
  id: string;
  threadId?: string;
  userId: string;
  deviceId: string;
  /** True when created from a paired Control CommandEnvelope. */
  remote: boolean;
  browser?: boolean;
  status: RunStatus;
  input: ContentPart[];
  messages: AgentMessage[];
  observations: Observation[];
  skillSelection?: import("../skills/matcher").SkillSelection;
  skill?: import("../skills/registry").Activation;
  skillDenied?: boolean;
  activeSkillId?: string;
  skillActivationId?: string;
  pendingApprovalId?: string;
  pendingToolCall?: ToolCallRequest;
  approvedToolCall?: ToolCallRequest;
  privacyMode: PrivacyMode;
  /** Model pinned to this conversation. Undefined follows the global default. */
  modelId?: string;
  /** Trace ID for the current turn (shared across all events in this turn). */
  traceId?: string;
  /** Event ID of the current turn's root `run.started` event. */
  rootEventId?: string;
  /** Latest rolling compaction summary persisted for this run. */
  compactionSummary?: CompactionSummary;
  /** Optional context window override (useful for tests or per-model sizing). */
  contextWindow?: number;
  /** Explicit per-run toggle for optional LLM semantic compaction. */
  enableLlmCompaction?: boolean;
  budgets: RunBudgets;
  counters: RunCounters;
  error?: string;
  title?: string;
  createdAt: number;
  updatedAt: number;
}

export type AgentModelResult =
  | { type: "message_delta"; messageId: string; delta: string }
  | { type: "tool_call"; toolCall: ToolCallRequest }
  | { type: "final"; messageId: string; text: string };

export const DEFAULT_BUDGETS: RunBudgets = {
  maxSteps: 20,
  maxToolCalls: 10,
  maxRuntimeMs: 5 * 60 * 1000,
  maxModelCalls: 20,
  toolTimeoutMs: 30 * 1000
};

export function createDefaultCounters(now = Date.now()): RunCounters {
  return {
    steps: 0,
    toolCalls: 0,
    modelCalls: 0,
    startedAt: now
  };
}

export function newId(prefix: string): string {
  return `${prefix}_${Math.random().toString(36).substring(2, 10)}`;
}
