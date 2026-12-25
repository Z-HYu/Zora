import { sqliteTable, text, integer, real, index, uniqueIndex } from "drizzle-orm/sqlite-core";

export const runs = sqliteTable('runs', {
  id: text('id').primaryKey(),
  deviceId: text('device_id').notNull(),
  status: text('status').notNull(),
  title: text('title'),
  inputJson: text('input_json').notNull(),
  modelId: text('model_id'),
  privacyMode: text('privacy_mode').notNull().default('local_only'),
  createdAt: integer('created_at').notNull(),
  updatedAt: integer('updated_at').notNull(),
});

export const messages = sqliteTable('messages', {
  id: text('id').primaryKey(),
  runId: text('run_id').notNull().references(() => runs.id),
  role: text('role').notNull(),
  contentJson: text('content_json').notNull(),
  createdAt: integer('created_at').notNull(),
});

export const toolCalls = sqliteTable('tool_calls', {
  id: text('id').primaryKey(),
  runId: text('run_id').notNull().references(() => runs.id),
  toolName: text('tool_name').notNull(),
  inputJson: text('input_json').notNull(),
  outputJson: text('output_json'),
  risk: text('risk').notNull(),
  status: text('status').notNull(),
  skillActivationId: text('skill_activation_id'),
  skillId: text('skill_id'), // Optional tracking of which skill invoked this tool
  createdAt: integer('created_at').notNull(),
  completedAt: integer('completed_at'),
});

export const approvals = sqliteTable('approvals', {
  id: text('id').primaryKey(),
  runId: text('run_id').notNull().references(() => runs.id),
  toolCallId: text('tool_call_id'),
  summary: text('summary').notNull(),
  detailsJson: text('details_json').notNull(),
  status: text('status').notNull(),
  createdAt: integer('created_at').notNull(),
  resolvedAt: integer('resolved_at'),
});

export const eventLog = sqliteTable('event_log', {
  id: text('id').primaryKey(),
  runId: text('run_id').notNull().references(() => runs.id),
  threadId: text('thread_id'),
  seq: integer('seq').notNull(),
  type: text('type').notNull(),
  source: text('source').notNull(),
  scope: text('scope').notNull(),
  traceId: text('trace_id'),
  parentEventId: text('parent_event_id'),
  payloadJson: text('payload_json').notNull(),
  createdAt: integer('created_at').notNull(),
}, (table) => [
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

export const runSummaries = sqliteTable('run_summaries', {
  id: text('id').primaryKey(),
  runId: text('run_id').notNull().references(() => runs.id),
  summaryJson: text('summary_json').notNull(),
  compactedUpToMessageId: text('compacted_up_to_message_id'),
  messageCount: integer('message_count').notNull(),
  beforeTokens: integer('before_tokens').notNull(),
  afterTokens: integer('after_tokens').notNull(),
  createdAt: integer('created_at').notNull(),
}, (table) => [
  index('idx_run_summaries_run').on(table.runId, table.createdAt)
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
  runId: text('run_id').notNull().references(() => runs.id),
  traceId: text('trace_id'),
  digest: text('digest'),
  version: text('version'),
  selection: text('selection'),
  matchScore: integer('match_score').notNull(), // Match score * 100 to store as int
  reason: text('reason'),
  status: text('status').notNull(), // "activated" | "completed" | "failed"
  createdAt: integer('created_at').notNull(),
  completedAt: integer('completed_at'),
});
