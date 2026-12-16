/// Zora Agent Runtime 协议模型（Flutter 侧）。
///
/// # 本文件包含
/// - [ZoraEvent]：WebSocket 下行事件 envelope（与 `docs/event-protocol.md` 对齐）
///
/// # 不包含
/// - 连接逻辑（见 [AgentClient]）
/// - 状态聚合（见 [EventReducer]）
///
/// # 未来扩展
/// - 新增字段时：同步改 `fromJson`、后端 Zod schema、文档 event-protocol
/// - 建议陆续补：`ZoraCommand`、强类型 payload（按 event.type 分 sealed class）
/// - 不要在此文件写业务 reduce 或 UI 逻辑
library;

/// 从 Agent Runtime 收到的统一事件。
///
/// 所有 timeline / 列表刷新都应基于本模型，而不是原始 JSON Map。
class ZoraEvent {
  final String eventId;
  final String type;
  final String? runId;
  final String? threadId;
  final int seq;
  final int createdAt;
  final String source;
  final String scope;
  final String? traceId;
  final String? parentEventId;
  final dynamic payload;
  final bool isReplay;

  ZoraEvent({
    required this.eventId,
    required this.type,
    this.runId,
    this.threadId,
    required this.seq,
    required this.createdAt,
    required this.source,
    required this.scope,
    this.traceId,
    this.parentEventId,
    required this.payload,
    this.isReplay = false,
  });

  factory ZoraEvent.fromJson(Map<String, dynamic> json) {
    return ZoraEvent(
      eventId: json['event_id'] as String,
      type: json['type'] as String,
      runId: json['run_id'] as String?,
      threadId: json['thread_id'] as String?,
      seq: json['seq'] as int,
      createdAt: json['created_at'] as int,
      source: json['source'] as String,
      scope: json['scope'] as String,
      traceId: json['trace_id'] as String?,
      parentEventId: json['parent_event_id'] as String?,
      payload: json['payload'],
      isReplay: json['is_replay'] as bool? ?? false,
    );
  }

  /// Wire-format map for debug / copy JSON.
  Map<String, dynamic> toJson() => {
        'event_id': eventId,
        'type': type,
        if (runId != null) 'run_id': runId,
        if (threadId != null) 'thread_id': threadId,
        'seq': seq,
        'created_at': createdAt,
        'source': source,
        'scope': scope,
        if (traceId != null) 'trace_id': traceId,
        if (parentEventId != null) 'parent_event_id': parentEventId,
        'payload': payload,
        'is_replay': isReplay,
      };
}
