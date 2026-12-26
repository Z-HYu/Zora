/// Flutter-side wire event envelopes. Transport, reduction, and presentation
/// belong to their separate layers.
library;

import 'dart:convert';

/// Decoded Runtime event envelope.
///
/// Wire contract: docs/event-protocol.md and Runtime event schema. Parsing does
/// not prove sequence completeness or validate the entire type-specific payload.
class ZoraEvent {
  /// Protocol identity used for deduplication; not an ordering key.
  final String eventId;

  /// Type discriminator determining the payload schema.
  final String type;

  /// Owning run identifier; absent for workspace-level responses.
  final String? runId;

  /// Conversation thread identifier, when supplied.
  final String? threadId;

  /// One-based position of the run in its thread. Local echoes have no position.
  final int? runSeq;

  /// Sequence within a run; zero is used for management responses.
  final int seq;

  /// Unix epoch timestamp in milliseconds, not seconds.
  final int createdAt;

  /// Origin: user, agent, tool, model, system, or remote.
  final String source;

  /// Delivery scope: local, remote, or relay; not authorization.
  final String scope;

  /// Optional cross-component trace identifier.
  final String? traceId;

  /// Optional parent event identifier for causal correlation.
  final String? parentEventId;

  /// Type-specific data; may contain sensitive content.
  final dynamic payload;

  /// V2 replay page correlation, separate from the persistent event identity.
  final String? commandId;

  /// Historical replay flag, not an indication that replay is complete.
  final bool isReplay;

  ZoraEvent({
    required this.eventId,
    required this.type,
    this.runId,
    this.threadId,
    this.runSeq,
    required this.seq,
    required this.createdAt,
    required this.source,
    required this.scope,
    this.traceId,
    this.parentEventId,
    required this.payload,
    this.commandId,
    this.isReplay = false,
  });

  /// Decode AG-UI once at the transport boundary. The reducer uses domain names.
  factory ZoraEvent.fromJson(Map<String, dynamic> json) {
    final m = json['metadata'] as Map<String, dynamic>;
    final seq = m['seq'] as int;
    final runSeq = m['runSeq'] as int?;
    final runId = (json['runId'] ?? m['runId']) as String?;
    final threadId = (json['threadId'] ?? m['threadId']) as String?;
    if (seq < 0 ||
        (runId != null &&
            seq > 0 &&
            (runSeq == null || runSeq < 1 || threadId == null))) {
      throw const FormatException('Invalid AG-UI sequence or owner');
    }
    final type = json['type'] as String;
    final id = json['messageId'];
    final tool = json['toolCallId'] ?? m['toolCallId'];
    final name = json['toolCallName'] ?? m['toolName'];
    final message = {
      'message_id': id,
      'role': json['role'] ?? m['role'],
      'delta': ?json['delta'],
      'attachments': ?m['attachments'],
      'remote': ?m['remote'],
      'direct_image': ?m['directImage'],
      'privacy_mode': ?m['privacyMode'],
      'skill_selection': ?m['skillSelection'],
      'tool_call_id': ?tool,
      'tool_name': ?name,
    };
    final cancelled = json['outcome']?['type'] == 'cancelled';
    final (kind, payload) = switch (type) {
      'CUSTOM' => (json['name'] as String, json['value']),
      'RUN_STARTED' => ('run.started', {'status': 'running'}),
      'RUN_FINISHED' => (
        cancelled ? 'run.cancelled' : 'run.completed',
        {
          'status': cancelled ? 'cancelled' : 'completed',
          'duration_ms': ?m['durationMs'],
          'reason': ?m['reason'],
          'interrupted_message_id': ?m['interruptedMessageId'],
        },
      ),
      'RUN_ERROR' => (
        'run.failed',
        {
          'status': 'failed',
          'error': json['message'],
          'duration_ms': ?m['durationMs'],
        },
      ),
      'STEP_STARTED' || 'STEP_FINISHED' => (
        type == 'STEP_STARTED' ? 'step.started' : 'step.finished',
        {...m, 'step_name': json['stepName'], 'source': m['routeSource']},
      ),
      'TEXT_MESSAGE_START' => ('message.started', message),
      'TEXT_MESSAGE_CONTENT' => ('message.delta', message),
      'TEXT_MESSAGE_END' => ('message.completed', message),
      'REASONING_START' => ('reasoning.started', message),
      'REASONING_END' => ('reasoning.completed', message),
      'REASONING_MESSAGE_START' => ('reasoning.message.started', message),
      'REASONING_MESSAGE_CONTENT' => ('reasoning.message.delta', message),
      'REASONING_MESSAGE_END' => ('reasoning.message.completed', message),
      'REASONING_ENCRYPTED_VALUE' => (
        'reasoning.encrypted',
        {
          'message_id': json['entityId'],
          'subtype': json['subtype'],
          'encrypted_value': json['encryptedValue'],
        },
      ),
      'TOOL_CALL_START' => (
        'tool.requested',
        {
          'tool_call_id': tool,
          'tool_name': name,
          'message_id': json['parentMessageId'],
          'preview': m['preview'],
          'risk': m['risk'],
          'skill_id': m['skillId'],
          'requires_approval': m['requiresApproval'],
          'image_layout': ?m['imageLayout'],
        },
      ),
      'TOOL_CALL_ARGS' => (
        'tool.args_delta',
        {'tool_call_id': tool, 'delta': json['delta']},
      ),
      'TOOL_CALL_END' => ('tool.arguments_completed', {'tool_call_id': tool}),
      'TOOL_CALL_RESULT' => (
        'tool.${m['toolStatus']}',
        {
          'message_id': id,
          'tool_call_id': tool,
          'tool_name': name,
          'duration_ms': ?m['durationMs'],
          'reason': ?m['reason'],
          'result': jsonDecode(json['content'] as String),
        },
      ),
      'ACTIVITY_SNAPSHOT' || 'ACTIVITY_DELTA' => (
        type == 'ACTIVITY_SNAPSHOT' ? 'activity.snapshot' : 'activity.delta',
        {
          'message_id': id,
          'activity_type': json['activityType'],
          'content': ?json['content'],
          'patch': ?json['patch'],
        },
      ),
      _ => throw FormatException('Unsupported AG-UI event $type'),
    };
    return ZoraEvent(
      eventId: m['eventId'] as String,
      type: kind,
      runId: runId,
      threadId: threadId,
      runSeq: runSeq,
      seq: seq,
      createdAt: json['timestamp'] as int,
      source: m['source'] as String,
      scope: m['scope'] as String,
      traceId: m['traceId'] as String?,
      parentEventId: m['parentEventId'] as String?,
      payload: payload,
      commandId: m['commandId'] as String?,
      isReplay: m['isReplay'] as bool? ?? false,
    );
  }

  /// Local diagnostic export of the reduced event. Includes sensitive data.
  Map<String, dynamic> toJson() => {
    'event_id': eventId,
    'type': type,
    if (runId != null) 'run_id': runId,
    if (threadId != null) 'thread_id': threadId,
    'run_seq': ?runSeq,
    'seq': seq,
    'created_at': createdAt,
    'source': source,
    'scope': scope,
    if (traceId != null) 'trace_id': traceId,
    if (parentEventId != null) 'parent_event_id': parentEventId,
    'payload': payload,
    'command_id': ?commandId,
    'is_replay': isReplay,
  };
}
