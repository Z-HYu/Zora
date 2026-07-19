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
  final Map<String, ZoraEvent> pendingApprovals;
  final bool isTerminal;
  final Set<String> seenEventIds;

  const RunTimelineState({
    this.events = const [],
    this.messages = const {},
    this.reasoning = const {},
    this.pendingApprovals = const {},
    this.isTerminal = false,
    this.seenEventIds = const {},
  });

  RunTimelineState copyWith({
    List<ZoraEvent>? events,
    Map<String, String>? messages,
    Map<String, String>? reasoning,
    Map<String, ZoraEvent>? pendingApprovals,
    bool? isTerminal,
    Set<String>? seenEventIds,
  }) {
    return RunTimelineState(
      events: events ?? this.events,
      messages: messages ?? this.messages,
      reasoning: reasoning ?? this.reasoning,
      pendingApprovals: pendingApprovals ?? this.pendingApprovals,
      isTerminal: isTerminal ?? this.isTerminal,
      seenEventIds: seenEventIds ?? this.seenEventIds,
    );
  }
}

/// 工作区级列表状态（runs 侧栏、顶栏审批角标）。
class WorkspaceEventState {
  final List<dynamic> runs;
  final List<dynamic> approvals;

  const WorkspaceEventState({
    this.runs = const [],
    this.approvals = const [],
  });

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

  /// 归约单 run 时间线。重复 [event.eventId] 返回 null。
  RunTimelineState? reduceTimeline(RunTimelineState current, ZoraEvent event) {
    if (current.seenEventIds.contains(event.eventId)) {
      return null;
    }

    final seen = {...current.seenEventIds, event.eventId};
    final events = [...current.events, event];
    final messages = Map<String, String>.from(current.messages);
    final reasoning = Map<String, String>.from(current.reasoning);
    final pending = Map<String, ZoraEvent>.from(current.pendingApprovals);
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
      } else if (event.type == 'approval.requested') {
        final approvalId = payload['approval_id']?.toString();
        if (approvalId != null && approvalId.isNotEmpty) {
          pending[approvalId] = event;
        }
      } else if (event.type == 'approval.resolved') {
        final approvalId = payload['approval_id']?.toString();
        if (approvalId != null) {
          pending.remove(approvalId);
        }
      }
    }

    // Multi-turn reuses the same run_id: a new start re-opens the timeline.
    if (event.type == 'run.started') {
      isTerminal = false;
    } else if (event.type == 'run.completed' || event.type == 'run.failed') {
      isTerminal = true;
    }

    return RunTimelineState(
      events: events,
      messages: messages,
      reasoning: reasoning,
      pendingApprovals: pending,
      isTerminal: isTerminal,
      seenEventIds: seen,
    );
  }

  /// 归约工作区列表。与 timeline 无关的事件返回 null。
  WorkspaceEventState? reduceWorkspace(
    WorkspaceEventState current,
    ZoraEvent event,
  ) {
    switch (event.type) {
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
