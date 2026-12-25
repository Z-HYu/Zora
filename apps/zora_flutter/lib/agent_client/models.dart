/// Flutter-side wire event envelopes. Transport, reduction, and presentation
/// belong to their separate layers.
library;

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

  /// Decodes wire keys; invalid required types may throw.
  factory ZoraEvent.fromJson(Map<String, dynamic> json) {
    final seq = json['seq'] as int;
    final runSeq = json['run_seq'] as int?;
    if (json['run_id'] != null && seq > 0 && (runSeq == null || runSeq < 1)) {
      throw const FormatException('Run events require a positive run_seq');
    }
    return ZoraEvent(
      eventId: json['event_id'] as String,
      type: json['type'] as String,
      runId: json['run_id'] as String?,
      threadId: json['thread_id'] as String?,
      runSeq: runSeq,
      seq: seq,
      createdAt: json['created_at'] as int,
      source: json['source'] as String,
      scope: json['scope'] as String,
      traceId: json['trace_id'] as String?,
      parentEventId: json['parent_event_id'] as String?,
      payload: json['payload'],
      commandId: json['command_id'] as String?,
      isReplay: json['is_replay'] as bool? ?? false,
    );
  }

  /// Wire-format map for explicit serialization; includes sensitive payload.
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
