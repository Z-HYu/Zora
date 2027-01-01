import { sql } from "drizzle-orm";
import { sqliteTable, text, integer, real, index, uniqueIndex, foreignKey, check, primaryKey } from "drizzle-orm/sqlite-core";

// The partial unique index and the runtime's active-run query share this predicate.
export const activeRunCondition =
  "status IN ('pending', 'running', 'waiting_for_approval', 'waiting_for_user_input', 'paused')";

export const threads = sqliteTable('threads', {
  id: text('id').primaryKey(),
  title: text('title').notNull(),
  createdAt: integer('created_at').notNull(),
  updatedAt: integer('updated_at').notNull(),
});

/** A deleted thread ID cannot be reused by a delayed first-turn request. */
export const deletedThreads = sqliteTable('deleted_threads', {
  id: text('id').primaryKey(),
});

export const runs = sqliteTable('runs', {
  id: text('id').primaryKey(),
  threadId: text('thread_id').notNull().references(() => threads.id, { onDelete: 'cascade' }),
  runSeq: integer('run_seq').notNull(),
  deviceId: text('device_id').notNull(),
  status: text('status').notNull(),
  inputJson: text('input_json').notNull(),
  locale: text('locale').notNull().default('zh'),
  modelId: text('model_id'),
  /** 本轮工具请求上限。未指定和升级前的记录沿用运行时默认值。 */
  maxToolCalls: integer('max_tool_calls'),
  privacyMode: text('privacy_mode').notNull().default('local_only'),
  startedAt: integer('started_at').notNull(),
  completedAt: integer('completed_at'),
  updatedAt: integer('updated_at').notNull(),
}, (table) => [
  uniqueIndex('uq_runs_thread_id').on(table.threadId, table.id),
  check('positive_run_seq', sql`typeof(${table.runSeq}) = 'integer' AND ${table.runSeq} >= 1`),
  uniqueIndex('uq_runs_thread_seq').on(table.threadId, table.runSeq),
  uniqueIndex('uq_runs_active_thread').on(table.threadId).where(sql.raw(activeRunCondition)),
]);

export const messages = sqliteTable('messages', {
  id: text('id').primaryKey(),
  runId: text('run_id').notNull(),
  threadId: text('thread_id').notNull(),
  role: text('role').notNull(),
  contentJson: text('content_json').notNull(),
  lastSeq: integer('last_seq').notNull().default(0),
  frameCount: integer('frame_count').notNull().default(0),
  updatedAt: integer('updated_at').notNull().default(0),
  createdAt: integer('created_at').notNull(),
}, (table) => [
  foreignKey({ columns: [table.threadId, table.runId], foreignColumns: [runs.threadId, runs.id] })
    .onDelete('cascade'),
  uniqueIndex('uq_messages_run_id').on(table.runId, table.id),
  uniqueIndex('uq_messages_thread_id').on(table.threadId, table.id),
  index('idx_messages_thread').on(table.threadId),
  check('nonnegative_message_seq', sql`${table.lastSeq} >= 0`),
  check('nonnegative_frame_count', sql`${table.frameCount} >= 0`)
]);

/** Durable, ordered staging for the active execution only. */
export const messageFrames = sqliteTable('message_frames', {
  runId: text('run_id').notNull().references(() => runs.id, { onDelete: 'cascade' }),
  seq: integer('seq').notNull(),
  messageId: text('message_id'),
  frameJson: text('frame_json').notNull(),
}, table => [
  primaryKey({ columns: [table.runId, table.seq] }),
  foreignKey({ columns: [table.runId, table.messageId], foreignColumns: [messages.runId, messages.id] })
    .onDelete('cascade'),
  index('idx_message_frames_owner').on(table.runId, table.messageId, table.seq),
  check('positive_frame_seq', sql`typeof(${table.seq}) = 'integer' AND ${table.seq} >= 1`),
  check('valid_frame', sql`json_valid(${table.frameJson}) AND json_type(${table.frameJson}) = 'object'`)
]);

export const toolCalls = sqliteTable('tool_calls', {
  id: text('id').primaryKey(),
  runId: text('run_id').notNull(),
  messageId: text('message_id').notNull(),
  /** 同一助手消息内的声明次序，从 0 开始。旧数据和单工具调用均为 0。 */
  callIndex: integer('call_index').notNull().default(0),
  toolName: text('tool_name').notNull(),
  inputJson: text('input_json').notNull(),
  outputJson: text('output_json'),
  /** 仅供同一轮的模型续接使用，任务结束后清空。 */
  nativeCallJson: text('native_call_json'),
  risk: text('risk').notNull(),
  status: text('status').notNull(),
  skillActivationId: text('skill_activation_id'),
  skillId: text('skill_id'), // Optional tracking of which skill invoked this tool
  createdAt: integer('created_at').notNull(),
  completedAt: integer('completed_at'),
}, (table) => [
  foreignKey({ columns: [table.runId, table.messageId], foreignColumns: [messages.runId, messages.id] })
    .onDelete('cascade'),
  uniqueIndex('uq_tool_calls_run_id').on(table.runId, table.id),
  index('idx_tool_calls_message').on(table.runId, table.messageId)
]);

export const approvals = sqliteTable('approvals', {
  id: text('id').primaryKey(),
  runId: text('run_id').notNull(),
  toolCallId: text('tool_call_id').notNull(),
  summary: text('summary').notNull(),
  detailsJson: text('details_json').notNull(),
  status: text('status').notNull(),
  createdAt: integer('created_at').notNull(),
  resolvedAt: integer('resolved_at'),
}, (table) => [
  foreignKey({ columns: [table.runId, table.toolCallId], foreignColumns: [toolCalls.runId, toolCalls.id] })
    .onDelete('cascade'),
  index('idx_approvals_run_status').on(table.runId, table.status)
]);

export const eventLog = sqliteTable('event_log', {
  id: text('id').primaryKey(),
  runId: text('run_id').notNull(),
  threadId: text('thread_id').notNull(),
  seq: integer('seq').notNull(),
  type: text('type').notNull(),
  source: text('source').notNull(),
  scope: text('scope').notNull(),
  traceId: text('trace_id'),
  parentEventId: text('parent_event_id'),
  payloadJson: text('payload_json').notNull(),
  createdAt: integer('created_at').notNull(),
}, (table) => [
  foreignKey({ columns: [table.threadId, table.runId], foreignColumns: [runs.threadId, runs.id] })
    .onDelete('cascade'),
  check('positive_event_seq', sql`typeof(${table.seq}) = 'integer' AND ${table.seq} >= 1`),
  uniqueIndex('uq_event_log_run_seq').on(table.runId, table.seq)
]);

export const auditEvents = sqliteTable('audit_events', {
  id: text('id').primaryKey(),
  runId: text('run_id'),
  actorId: text('actor_id'),
  eventType: text('event_type').notNull(),
  payloadJson: text('payload_json').notNull(),
  createdAt: integer('created_at').notNull(),
});

export const modelEndpoints = sqliteTable('model_endpoints', {
  id: text('id').primaryKey(),
  name: text('name').notNull(),
  endpoint: text('endpoint').notNull(),
  apiKey: text('api_key').notNull(),
  modelId: text('model_id').notNull(),
  purpose: text('purpose').notNull().default('chat'),
  isActive: integer('is_active').notNull(), // 0 = inactive, 1 = active
  createdAt: integer('created_at').notNull(),
  provider: text('provider').notNull().default('openai_compatible'),
  supportsThinking: integer('supports_thinking').notNull().default(0),
  supportsDisableThinking: integer('supports_disable_thinking').notNull().default(0),
  thinkingControl: text('thinking_control').notNull().default('none'),
  thinkingOffValue: text('thinking_off_value'),
  defaultThinking: text('default_thinking').notNull().default('off'),
  parametersJson: text('parameters_json').notNull().default('{}'),
  contextWindow: integer('context_window'),
});

export const threadSummaries = sqliteTable('thread_summaries', {
  id: text('id').primaryKey(),
  threadId: text('thread_id').notNull().references(() => threads.id, { onDelete: 'cascade' }),
  summary: text('summary').notNull(),
  compactedUpToMessageId: text('compacted_up_to_message_id'),
  messageCount: integer('message_count').notNull(),
  beforeTokens: integer('before_tokens').notNull(),
  afterTokens: integer('after_tokens').notNull(),
  createdAt: integer('created_at').notNull(),
}, (table) => [
  foreignKey({
    columns: [table.threadId, table.compactedUpToMessageId],
    foreignColumns: [messages.threadId, messages.id]
  }).onDelete('cascade'),
  index('idx_thread_summaries_thread').on(table.threadId, table.createdAt)
]);

export const memories = sqliteTable('memories', {
  id: text('id').primaryKey(),
  kind: text('kind').notNull(),
  source: text('source').notNull(),
  scope: text('scope').notNull().default('device'),
  content: text('content').notNull(),
  summary: text('summary'),
  contentHash: text('content_hash').notNull(),
  metadataJson: text('metadata_json').notNull(),
  privacyClass: text('privacy_class').notNull().default('private'),
  pinned: integer('pinned').notNull().default(0),
  confidence: real('confidence').notNull().default(1.0),
  accessCount: integer('access_count').notNull().default(0),
  scoreBoost: real('score_boost').notNull().default(0),
  ttlMs: integer('ttl_ms'),
  expiresAt: integer('expires_at'),
  createdAt: integer('created_at').notNull(),
  updatedAt: integer('updated_at').notNull(),
  deletedAt: integer('deleted_at'),
}, (table) => [
  index('idx_memories_kind').on(table.kind),
  index('idx_memories_hash').on(table.kind, table.contentHash),
  index('idx_memories_expires').on(table.expiresAt)
]);

export const skills = sqliteTable('skills', {
  id: text('id').primaryKey(),
  name: text('name').notNull(),
  version: text('version').notNull(),
  description: text('description').notNull(),
  path: text('path').notNull(),
  enabled: integer('enabled').notNull(), // 0 = disabled, 1 = enabled
  source: text('source'),
  origin: text('origin'),
  digest: text('digest'),
  issue: text('issue'),
  auto: integer('auto').notNull().default(1),
  revision: integer('revision').notNull().default(0),
  metadataJson: text('metadata_json').notNull(),
  installedAt: integer('installed_at').notNull(),
  updatedAt: integer('updated_at').notNull(),
});

export const skillActivations = sqliteTable('skill_activations', {
  id: text('id').primaryKey(),
  skillId: text('skill_id').notNull(),
  runId: text('run_id').notNull().references(() => runs.id, { onDelete: 'cascade' }),
  traceId: text('trace_id'),
  digest: text('digest'),
  version: text('version'),
  selection: text('selection'),
  matchScore: integer('match_score').notNull(), // Match score * 100 to store as int
  reason: text('reason'),
  status: text('status').notNull(), // "activated" | "completed" | "failed"
  createdAt: integer('created_at').notNull(),
  completedAt: integer('completed_at'),
}, (table) => [
  index('idx_skill_activations_run').on(table.runId)
]);
