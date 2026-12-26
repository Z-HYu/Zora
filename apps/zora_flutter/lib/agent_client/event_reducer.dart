/// Pure event reduction shared by live streams, replay and thread history.
library;

import 'dart:collection';

import 'models.dart';
import 'run_operation.dart';

part 'run_accumulator.dart';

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

  /// The local echo is separate from Runtime messages and replay cursors.
  final RunOperation? pendingTurn;

  bool get isTerminal =>
      pendingTurn?.busy != true &&
      (runStatus == null
          ? activeRunId == null && events.isNotEmpty
          : RunStatus.parse(runStatus).isTerminal);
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
    this.pendingTurn,
    this.seenEventIds = const {},
  });

  RunTimelineState copyWith({
    List<ZoraEvent>? events,
    Map<String, String>? messages,
    Map<String, String>? reasoning,
    Map<String, String>? toolArgs,
    Map<String, ZoraEvent>? pendingApprovals,
    String? runStatus,
    RunOperation? pendingTurn,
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
      pendingTurn: pendingTurn ?? this.pendingTurn,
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

  /// Creates one writer for a run's contiguous event prefix.
  ///
  /// The owning coordinator verifies run identity and order before appending.
  RunAccumulator newRun() => RunAccumulator._();

  /// Pure single-event reduction for detached states and one-shot consumers.
  /// Streaming callers retain [newRun] and publish once per batch.
  RunTimelineState? reduceTimeline(RunTimelineState current, ZoraEvent event) {
    if (current.seenEventIds.contains(event.eventId)) return null;
    final values = _RunValues(current)..apply(event);
    return values.snapshot(
      event.runId,
      UnmodifiableListView([...current.events, event]),
      UnmodifiableSetView({...current.seenEventIds, event.eventId}),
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
