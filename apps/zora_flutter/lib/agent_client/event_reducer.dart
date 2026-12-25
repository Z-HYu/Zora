/// Pure event reduction shared by live streams, replay and thread history.
library;

import 'dart:collection';

import 'models.dart';

/// Immutable presentation state for a run or an ordered thread timeline.
class RunTimelineState {
  /// The run that owns live controls and pending approvals, if any.
  final String? activeRunId;

  /// The active run or the most recent execution when the thread is idle.
  final String? displayRunId;

  final List<ZoraEvent> events;
  final Map<String, String> messages;

  /// Reasoning message text by message_id (from reasoning.message.delta).
  final Map<String, String> reasoning;

  /// Streaming tool arguments JSON by tool_call_id (from tool.args_delta).
  final Map<String, String> toolArgs;
  final Map<String, ZoraEvent> pendingApprovals;

  /// Latest known run status (`running`, `paused`, `waiting_for_approval`, `completed`, `failed`, `cancelled`).
  final String? runStatus;
  final bool isTerminal;
  final Set<String> seenEventIds;

  const RunTimelineState({
    this.activeRunId,
    this.displayRunId,
    this.events = const [],
    this.messages = const {},
    this.reasoning = const {},
    this.toolArgs = const {},
    this.pendingApprovals = const {},
    this.runStatus,
    this.isTerminal = false,
    this.seenEventIds = const {},
  });

  RunTimelineState copyWith({
    List<ZoraEvent>? events,
    Map<String, String>? messages,
    Map<String, String>? reasoning,
    Map<String, String>? toolArgs,
    Map<String, ZoraEvent>? pendingApprovals,
    String? runStatus,
    bool? isTerminal,
    Set<String>? seenEventIds,
  }) {
    return RunTimelineState(
      activeRunId: activeRunId,
      displayRunId: displayRunId,
      events: events ?? this.events,
      messages: messages ?? this.messages,
      reasoning: reasoning ?? this.reasoning,
      toolArgs: toolArgs ?? this.toolArgs,
      pendingApprovals: pendingApprovals ?? this.pendingApprovals,
      runStatus: runStatus ?? this.runStatus,
      isTerminal: isTerminal ?? this.isTerminal,
      seenEventIds: seenEventIds ?? this.seenEventIds,
    );
  }
}

/// Thread summaries and pending approvals shared by the workspace.
class WorkspaceEventState {
  final List<Map<String, dynamic>> threads;
  final List<Map<String, dynamic>> approvals;

  const WorkspaceEventState({
    this.threads = const [],
    this.approvals = const [],
  });

  WorkspaceEventState copyWith({
    List<Map<String, dynamic>>? threads,
    List<Map<String, dynamic>>? approvals,
  }) {
    return WorkspaceEventState(
      threads: threads ?? this.threads,
      approvals: approvals ?? this.approvals,
    );
  }
}

/// 纯状态机：Event in → 新 state out（null 表示忽略该事件）。
class EventReducer {
  const EventReducer();

  // Management replies have seq=0 and are correlated by command_id, outside run timelines.
  Map<String, dynamic>? skillReply(ZoraEvent event) {
    if (!const {
          'skill.list_response',
          'skill.changed',
          'skill.response',
          'skill.error',
          'error',
        }.contains(event.type) ||
        event.payload is! Map) {
      return null;
    }
    return Map<String, dynamic>.from(event.payload as Map);
  }

  /// 归约单 run 时间线。重复 [event.eventId] 返回 null。
  RunTimelineState? reduceTimeline(RunTimelineState current, ZoraEvent event) {
    if (current.seenEventIds.contains(event.eventId)) {
      return null;
    }

    final seen = {...current.seenEventIds, event.eventId};
    final events = [...current.events, event];
    final messages = Map<String, String>.from(current.messages);
    final reasoning = Map<String, String>.from(current.reasoning);
    final toolArgs = Map<String, String>.from(current.toolArgs);
    final pending = Map<String, ZoraEvent>.from(current.pendingApprovals);
    var runStatus = current.runStatus;
    var isTerminal = current.isTerminal;

    // JSON payload is often Map (not always Map<String, dynamic>); use loose check.
    final rawPayload = event.payload;
    if (rawPayload is Map) {
      final payload = Map<String, dynamic>.from(rawPayload);

      if (event.type == 'message.started' ||
          event.type == 'message.delta' ||
          event.type == 'message.completed') {
        final msgId = payload['message_id']?.toString();
        if (msgId != null && msgId.isNotEmpty) {
          // Only deltas carry text; started/completed still ensure the key exists.
          final delta = payload['delta']?.toString() ?? '';
          if (delta.isNotEmpty) {
            messages[msgId] = (messages[msgId] ?? '') + delta;
          } else {
            messages.putIfAbsent(msgId, () => '');
          }
        }
      } else if (event.type == 'reasoning.message.delta' ||
          event.type == 'reasoning.message.started' ||
          event.type == 'reasoning.started') {
        final msgId = payload['message_id']?.toString();
        if (msgId != null && msgId.isNotEmpty) {
          final delta = payload['delta']?.toString() ?? '';
          if (delta.isNotEmpty) {
            reasoning[msgId] = (reasoning[msgId] ?? '') + delta;
          } else {
            reasoning.putIfAbsent(msgId, () => '');
          }
        }
      } else if (event.type == 'tool.args_delta') {
        final tid = payload['tool_call_id']?.toString();
        if (tid != null && tid.isNotEmpty) {
          final delta = payload['delta']?.toString() ?? '';
          toolArgs[tid] = (toolArgs[tid] ?? '') + delta;
        }
      } else if (event.type == 'approval.requested') {
        final approvalId = payload['approval_id']?.toString();
        if (approvalId != null && approvalId.isNotEmpty) {
          pending[approvalId] = event;
        }
      } else if (event.type == 'approval.resolved' ||
          event.type == 'approval.expired') {
        final approvalId = payload['approval_id']?.toString();
        if (approvalId != null) {
          pending.remove(approvalId);
        }
      } else if (event.type == 'run.status_changed') {
        final status = payload['status']?.toString();
        if (status != null && status.isNotEmpty) {
          runStatus = status;
          if (status == 'completed' ||
              status == 'failed' ||
              status == 'cancelled') {
            isTerminal = true;
          } else if (status == 'running') {
            isTerminal = false;
          }
        }
      }
    }

    // Each new run has its own sequence, starting at one.
    if (event.type == 'run.started' || event.type == 'run.resumed') {
      isTerminal = false;
      runStatus = 'running';
    } else if (event.type == 'run.paused') {
      runStatus = 'paused';
    } else if (event.type == 'run.completed') {
      isTerminal = true;
      runStatus = 'completed';
    } else if (event.type == 'run.failed') {
      isTerminal = true;
      runStatus = 'failed';
    } else if (event.type == 'run.cancelled') {
      isTerminal = true;
      runStatus = 'cancelled';
    }

    return RunTimelineState(
      activeRunId: isTerminal ? null : event.runId,
      displayRunId: event.runId,
      events: UnmodifiableListView(events),
      messages: UnmodifiableMapView(messages),
      reasoning: UnmodifiableMapView(reasoning),
      toolArgs: UnmodifiableMapView(toolArgs),
      pendingApprovals: UnmodifiableMapView(pending),
      runStatus: runStatus,
      isTerminal: isTerminal,
      seenEventIds: UnmodifiableSetView(seen),
    );
  }

  /// Only confirmed workspace events remove cached conversation data.
  Set<String> removedThreadIds(ZoraEvent event) {
    if (event.isReplay || event.payload is! Map) return const {};
    final payload = event.payload as Map;
    if (event.type == 'thread.deleted' && payload['thread_id'] is String) {
      return {payload['thread_id'] as String};
    }
    final ids = payload['thread_ids'];
    return event.type == 'thread.history_removed' && ids is List
        ? ids.whereType<String>().toSet()
        : const {};
  }

  /// Execution lists never replace the conversation sidebar.
  WorkspaceEventState? reduceWorkspace(
    WorkspaceEventState current,
    ZoraEvent event,
  ) {
    if (event.isReplay || event.payload is! Map) return null;
    final payload = event.payload as Map;
    switch (event.type) {
      case 'thread.deleted':
      case 'thread.history_removed':
        final removed = removedThreadIds(event);
        if (removed.isEmpty) return null;
        return current.copyWith(
          threads: current.threads
              .where((row) => !removed.contains(row['id']))
              .toList(),
          approvals: current.approvals
              .where((row) => !removed.contains(row['thread_id']))
              .toList(),
        );
      case 'thread.list_response':
        final rows = payload['threads'];
        if (rows is! List) return null;
        return current.copyWith(
          threads: rows
              .whereType<Map>()
              .map(Map<String, dynamic>.from)
              .toList(),
        );
      case 'approval.list_response':
        final rows = payload['approvals'];
        if (rows is! List) return null;
        return current.copyWith(
          approvals: rows
              .whereType<Map>()
              .map(Map<String, dynamic>.from)
              .toList(),
        );
      default:
        return null;
    }
  }
}
