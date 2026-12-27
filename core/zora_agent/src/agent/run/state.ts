import type { Locale } from "../../i18n/locale";
import type { ContentPart, PrivacyMode } from "../../events/protocol";
import type { CompactionSummary } from "../context/compactor";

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
  /** Set on committed and in-flight messages, omitted on synthetic prompt fragments. */
  runId?: string;
  threadId?: string;
  remote?: boolean;
  skillSelection?: import("../../skills/matcher").SkillSelection;
  role: AgentMessageRole;
  /** Text projection supplied to the model. */
  content: string;
  /** A stopped assistant reply retains its exact visible prefix for subsequent turns. */
  status?: "interrupted";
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
  /** Captured once so approvals, pause/resume and recovery use the same language. */
  readonly locale: Locale;
  id: string;
  /** UUID of the conversation that owns this execution. */
  threadId: string;
  /** One-based position assigned by SQLite when the run is created. */
  readonly runSeq: number;
  userId: string;
  deviceId: string;
  /** True when created from a paired Control CommandEnvelope. */
  remote: boolean;
  browser?: boolean;
  status: RunStatus;
  input: ContentPart[];
  /** Uncompacted thread history followed by this run's messages. */
  messages: AgentMessage[];
  observations: Observation[];
  skillSelection?: import("../../skills/matcher").SkillSelection;
  skill?: import("../../skills/registry").Activation;
  skillDenied?: boolean;
  activeSkillId?: string;
  skillActivationId?: string;
  pendingApprovalId?: string;
  pendingToolCall?: ToolCallRequest;
  approvedToolCall?: ToolCallRequest;
  /** A dispatched tool must settle or be cancelled before another agent step. */
  executingToolCallId?: string;
  privacyMode: PrivacyMode;
  /** Model pinned to this conversation. Undefined follows the global default. */
  modelId?: string;
  /** Trace ID for the current turn (shared across all events in this turn). */
  traceId?: string;
  /** Event ID of the current turn's root `run.started` event. */
  rootEventId?: string;
  /** Latest rolling compaction summary persisted for this thread. */
  compactionSummary?: CompactionSummary;
  /** Optional context window override (useful for tests or per-model sizing). */
  contextWindow?: number;
  /** Explicit per-run toggle for optional LLM semantic compaction. */
  enableLlmCompaction?: boolean;
  budgets: RunBudgets;
  counters: RunCounters;
  error?: string;
  createdAt: number;
  updatedAt: number;
}

export type AgentModelResult =
  | { type: "message_delta"; messageId: string; delta: string }
  | { type: "tool_call"; text: string; toolCall: ToolCallRequest }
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
