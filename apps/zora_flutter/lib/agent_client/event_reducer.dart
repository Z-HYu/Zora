/// 将 [ZoraEvent] 归约为 UI 可读状态的唯一入口。
///
/// # 本文件包含
/// - [RunTimelineState]：单 run 时间线（事件列表、消息拼接、待审批 map）
/// - [WorkspaceEventState]：工作区 runs / approvals 列表
/// - [EventReducer]：纯函数 reduce（无 IO、无 Flutter 依赖）
///
/// # 设计要点
/// - **去重**：按 `eventId` 忽略重复（live + replay 并存时必需）
/// - **message.delta**：累加到 `messages[message_id]`
/// - **reasoning.message.delta**：累加到 `reasoning[message_id]`
/// - **approval.***：维护 `pendingApprovals`
/// - Widget **禁止**再实现上述逻辑
///
/// # 未来扩展
/// - 新 timeline 事件：在 [EventReducer.reduceTimeline] 增加分支，并更新
///   `features/runs/widgets/run_timeline.dart` 的渲染 switch
/// - seq 缺口检测 / 自动 replay：在此层记录 `lastSeq`，由 ViewModel 触发
///   `AgentClient.replayRun`
/// - 强类型 payload：reducer 内解析后写入 typed state 字段
/// - 勿在此发网络请求；副作用留给 ViewModel / Repository
library;

import 'models.dart';

/// 单次 run 的时间线聚合状态（EventReducer 输出）。
class RunTimelineState {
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

/// 工作区级列表状态（runs 侧栏、顶栏审批角标）。
class WorkspaceEventState {
  final List<dynamic> runs;
  final List<dynamic> approvals;

  const WorkspaceEventState({this.runs = const [], this.approvals = const []});

  WorkspaceEventState copyWith({
    List<dynamic>? runs,
    List<dynamic>? approvals,
  }) {
    return WorkspaceEventState(
      runs: runs ?? this.runs,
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

    // Multi-turn reuses the same run_id: a new start re-opens the timeline.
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
      events: events,
      messages: messages,
      reasoning: reasoning,
      toolArgs: toolArgs,
      pendingApprovals: pending,
      runStatus: runStatus,
      isTerminal: isTerminal,
      seenEventIds: seen,
    );
  }

  Set<String> removedHistoryIds(ZoraEvent event) {
    if (event.type != 'run.history_removed' ||
        event.isReplay ||
        event.payload is! Map) {
      return const {};
    }
    final ids = (event.payload as Map)['ids'];
    return ids is List ? ids.whereType<String>().toSet() : const {};
  }

  /// 归约工作区列表。与 timeline 无关的事件返回 null。
  WorkspaceEventState? reduceWorkspace(
    WorkspaceEventState current,
    ZoraEvent event,
  ) {
    switch (event.type) {
      case 'run.history_removed':
        final removed = removedHistoryIds(event);
        if (removed.isEmpty) return null;
        return current.copyWith(
          runs: current.runs
              .where((row) => row is! Map || !removed.contains(row['id']))
              .toList(),
        );
      case 'run.list_response':
        if (event.payload is! Map) return null;
        final runs = (event.payload as Map)['runs'] as List<dynamic>? ?? [];
        return current.copyWith(runs: runs);
      case 'approval.list_response':
        if (event.payload is! Map) return null;
        final approvals =
            (event.payload as Map)['approvals'] as List<dynamic>? ?? [];
        return current.copyWith(approvals: approvals);
      default:
        return null;
    }
  }
}
