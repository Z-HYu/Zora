/// 将 [RunTimelineState] 编成有序 [TimelineItem]，供 UI 渲染。
///
/// # 顺序约定（多轮）
/// 以每次 `run.started` 切开一轮，轮内固定为：
///   用户消息 → 已开始 → 过程卡 → 推理区（仅 reasoning.*）→ 助手消息 → 完成/失败
///
/// 这样即使 event 流里 meta 与 message 交错异常，也不会把上一轮的「已完成」
/// 甩到下一轮对话后面。
library;

import '../../../agent_client/event_reducer.dart';
import '../../../agent_client/models.dart';

/// 时间线渲染单元。
sealed class TimelineItem {
  const TimelineItem();
}

class TimelineUserMessage extends TimelineItem {
  final String messageId;
  final String text;
  final int createdAt;
  const TimelineUserMessage({
    required this.messageId,
    required this.text,
    required this.createdAt,
  });
}

class TimelineAssistantMessage extends TimelineItem {
  final String messageId;
  final String text;
  final int createdAt;
  final bool streaming;
  const TimelineAssistantMessage({
    required this.messageId,
    required this.text,
    required this.createdAt,
    this.streaming = false,
  });
}

class TimelineMetaStarted extends TimelineItem {
  final int createdAt;
  /// True while this turn is still running — UI pulses the play icon (text stays「已开始」).
  final bool live;
  const TimelineMetaStarted({required this.createdAt, this.live = false});
}

class TimelineMetaCompleted extends TimelineItem {
  final int createdAt;
  final int? durationMs;
  const TimelineMetaCompleted({required this.createdAt, this.durationMs});
}

class TimelineMetaFailed extends TimelineItem {
  final int createdAt;
  final String error;
  const TimelineMetaFailed({required this.createdAt, required this.error});
}

enum ProcessStepKind { skill, tool, approval }

enum ProcessStepStatus { pending, running, done, failed, denied, waiting }

class ProcessStep {
  final String id;
  final ProcessStepKind kind;
  final ProcessStepStatus status;
  final String title;
  final String? detail;
  final int createdAt;
  final String? approvalId;
  final String? approvalSummary;
  final String? approvalCommand;
  /// Local PNG path from `screen.capture`. Exists on the Node filesystem.
  final String? imagePath;

  const ProcessStep({
    required this.id,
    required this.kind,
    required this.status,
    required this.title,
    this.detail,
    required this.createdAt,
    this.approvalId,
    this.approvalSummary,
    this.approvalCommand,
    this.imagePath,
  });
}

/// Pull a local image path out of a tool result payload.
String? imagePathFromToolResult(dynamic result) {
  if (result is! Map) return null;
  if (result['ok'] == false) return null;
  final path = result['path']?.toString();
  if (path == null || path.isEmpty) return null;
  final mime = result['mime']?.toString() ?? '';
  final lower = path.toLowerCase();
  if (mime.startsWith('image/') ||
      lower.endsWith('.png') ||
      lower.endsWith('.jpg') ||
      lower.endsWith('.jpeg') ||
      lower.endsWith('.webp')) {
    return path;
  }
  return null;
}

class TimelineProcess extends TimelineItem {
  final List<ProcessStep> steps;
  final bool isRunning;
  final bool forceExpand;
  /// Stable per-turn id (usually `run.started` createdAt) for enter animation keys.
  final String turnKey;
  const TimelineProcess({
    required this.steps,
    required this.isRunning,
    this.forceExpand = false,
    required this.turnKey,
  });
}

/// Visible reasoning summary from real `reasoning.*` events (not client-synthesized).
class TimelineReasoning extends TimelineItem {
  final String messageId;
  final String text;
  final int createdAt;
  final bool streaming;
  const TimelineReasoning({
    required this.messageId,
    required this.text,
    required this.createdAt,
    this.streaming = false,
  });
}

/// 从 reducer 状态构建渲染列表。
List<TimelineItem> buildTimelineItems(RunTimelineState state) {
  final events = state.events;
  if (events.isEmpty) return const [];

  final segments = _splitTurns(events);
  final items = <TimelineItem>[];

  for (var i = 0; i < segments.length; i++) {
    final isLast = i == segments.length - 1;
    items.addAll(
      _buildTurn(segments[i], state, isLastSegment: isLast),
    );
  }
  return items;
}

/// 每次 `run.started` 开启新一轮（首轮前的事件并入第一轮）。
List<List<ZoraEvent>> _splitTurns(List<ZoraEvent> events) {
  final segments = <List<ZoraEvent>>[];
  var current = <ZoraEvent>[];

  for (final e in events) {
    if (e.type == 'run.started' && current.isNotEmpty) {
      segments.add(current);
      current = <ZoraEvent>[];
    }
    current.add(e);
  }
  if (current.isNotEmpty) {
    segments.add(current);
  }
  return segments;
}

class _MsgAcc {
  final String id;
  String role;
  final int firstAt;
  bool completed;

  _MsgAcc({
    required this.id,
    required this.role,
    required this.firstAt,
    this.completed = false,
  });
}

List<TimelineItem> _buildTurn(
  List<ZoraEvent> turnEvents,
  RunTimelineState state, {
  required bool isLastSegment,
}) {
  int? startedAt;
  int? completedAt;
  String? failError;
  var hasTerminal = false;

  final messages = <String, _MsgAcc>{};
  final messageOrder = <String>[];

  final toolTitles = <String, String>{};
  final toolStatus = <String, ProcessStepStatus>{};
  final toolDetail = <String, String>{};
  final toolImage = <String, String>{};
  final toolOrder = <String>[];
  final toolAt = <String, int>{};
  final skillSteps = <ProcessStep>[];
  final approvalSteps = <ProcessStep>[];

  // Reasoning blocks in this turn: id → firstAt / completed
  final reasoningIds = <String>[];
  final reasoningFirstAt = <String, int>{};
  final reasoningCompleted = <String, bool>{};

  for (final e in turnEvents) {
    switch (e.type) {
      case 'run.started':
        startedAt = e.createdAt;
        break;
      case 'run.completed':
        hasTerminal = true;
        completedAt = e.createdAt;
        break;
      case 'run.failed':
        hasTerminal = true;
        completedAt = e.createdAt;
        failError = e.payload is Map
            ? ((e.payload as Map)['error']?.toString() ?? 'Execution failed')
            : 'Execution failed';
        break;
      case 'message.started':
      case 'message.delta':
      case 'message.completed':
        if (e.payload is! Map) break;
        final p = e.payload as Map;
        final id = p['message_id']?.toString();
        if (id == null) break;
        final role = p['role']?.toString() ?? 'assistant';
        if (!messages.containsKey(id)) {
          messages[id] = _MsgAcc(
            id: id,
            role: role,
            firstAt: e.createdAt,
          );
          messageOrder.add(id);
        } else {
          if (p['role'] != null) messages[id]!.role = role;
        }
        if (e.type == 'message.completed') {
          messages[id]!.completed = true;
        }
        break;
      case 'reasoning.started':
      case 'reasoning.message.started':
      case 'reasoning.message.delta':
      case 'reasoning.message.completed':
      case 'reasoning.completed':
        if (e.payload is! Map) break;
        final rid = (e.payload as Map)['message_id']?.toString();
        if (rid == null || rid.isEmpty) break;
        if (!reasoningIds.contains(rid)) {
          reasoningIds.add(rid);
          reasoningFirstAt[rid] = e.createdAt;
          reasoningCompleted[rid] = false;
        }
        if (e.type == 'reasoning.message.completed' ||
            e.type == 'reasoning.completed') {
          reasoningCompleted[rid] = true;
        }
        break;
      case 'skill.activated':
        if (e.payload is! Map) break;
        final p = e.payload as Map;
        final name = p['skill_name']?.toString() ?? 'Skill';
        final ver = p['version']?.toString() ?? '';
        final score = p['match_score'];
        skillSteps.add(
          ProcessStep(
            id: 'skill_${e.eventId}',
            kind: ProcessStepKind.skill,
            status: ProcessStepStatus.done,
            title: '已激活技能 · $name${ver.isNotEmpty ? ' v$ver' : ''}',
            detail: score != null ? '匹配评分 $score%' : null,
            createdAt: e.createdAt,
          ),
        );
        break;
      case 'tool.requested':
        if (e.payload is! Map) break;
        final p = e.payload as Map;
        final tid = p['tool_call_id']?.toString() ?? e.eventId;
        final name = p['tool_name']?.toString() ?? 'tool';
        if (!toolOrder.contains(tid)) toolOrder.add(tid);
        toolTitles[tid] = name;
        toolStatus[tid] = ProcessStepStatus.pending;
        toolAt[tid] = e.createdAt;
        final preview = p['preview'];
        if (preview != null) {
          toolDetail[tid] = preview is Map
              ? (preview['command'] ?? preview['path'] ?? preview).toString()
              : preview.toString();
        }
        break;
      case 'tool.started':
        if (e.payload is! Map) break;
        final tid = (e.payload as Map)['tool_call_id']?.toString() ??
            (toolOrder.isEmpty ? null : toolOrder.last);
        if (tid != null) toolStatus[tid] = ProcessStepStatus.running;
        break;
      case 'tool.completed':
        if (e.payload is! Map) break;
        final p = e.payload as Map;
        final tid = p['tool_call_id']?.toString() ??
            (toolOrder.isEmpty ? null : toolOrder.last);
        if (tid == null) break;
        toolStatus[tid] = ProcessStepStatus.done;
        final result = p['result'];
        final image = imagePathFromToolResult(result);
        if (image != null) {
          toolImage[tid] = image;
          if (result is Map && result['bytes'] != null) {
            toolDetail[tid] = 'PNG · ${result['bytes']} bytes';
          } else {
            toolDetail[tid] = 'PNG';
          }
        } else if (result is Map && result['unsupported'] == true) {
          toolDetail[tid] =
              result['error']?.toString() ?? 'unsupported on this platform';
        } else if (result != null) {
          final s = result.toString();
          toolDetail[tid] = s.length > 200 ? '${s.substring(0, 200)}…' : s;
        }
        break;
      case 'tool.failed':
        if (e.payload is! Map) break;
        final p = e.payload as Map;
        final tid = p['tool_call_id']?.toString() ??
            (toolOrder.isEmpty ? null : toolOrder.last);
        if (tid == null) break;
        toolStatus[tid] = ProcessStepStatus.failed;
        toolDetail[tid] =
            p['result']?.toString() ?? p['error']?.toString() ?? 'failed';
        break;
      case 'tool.denied':
        if (e.payload is! Map) break;
        final p = e.payload as Map;
        final tid = p['tool_call_id']?.toString() ??
            (toolOrder.isEmpty ? null : toolOrder.last);
        if (tid == null) break;
        toolStatus[tid] = ProcessStepStatus.denied;
        toolDetail[tid] = p['reason']?.toString() ?? 'denied';
        break;
      case 'approval.requested':
        if (e.payload is! Map) break;
        final p = e.payload as Map;
        final approvalId = p['approval_id']?.toString();
        if (approvalId == null) break;
        final pending = state.pendingApprovals.containsKey(approvalId);
        final details = p['details'];
        final cmd = details is Map
            ? (details['command'] ?? details['path'] ?? '').toString()
            : '';
        approvalSteps.removeWhere((s) => s.approvalId == approvalId);
        approvalSteps.add(
          ProcessStep(
            id: 'appr_$approvalId',
            kind: ProcessStepKind.approval,
            status:
                pending ? ProcessStepStatus.waiting : ProcessStepStatus.done,
            title: pending ? '等待审批' : '审批已处理',
            detail: p['summary']?.toString(),
            createdAt: e.createdAt,
            approvalId: approvalId,
            approvalSummary: p['summary']?.toString(),
            approvalCommand: cmd,
          ),
        );
        break;
      case 'approval.resolved':
        if (e.payload is! Map) break;
        final p = e.payload as Map;
        final decision = p['decision']?.toString() ?? 'approved';
        final approvalId = p['approval_id']?.toString() ?? '';
        var found = false;
        for (var i = 0; i < approvalSteps.length; i++) {
          if (approvalSteps[i].approvalId == approvalId) {
            found = true;
            approvalSteps[i] = ProcessStep(
              id: approvalSteps[i].id,
              kind: ProcessStepKind.approval,
              status: decision == 'approved'
                  ? ProcessStepStatus.done
                  : ProcessStepStatus.denied,
              title: decision == 'approved' ? '已批准执行' : '已拒绝执行',
              detail: approvalSteps[i].detail,
              createdAt: e.createdAt,
              approvalId: approvalId,
              approvalSummary: approvalSteps[i].approvalSummary,
              approvalCommand: approvalSteps[i].approvalCommand,
            );
          }
        }
        if (!found) {
          approvalSteps.add(
            ProcessStep(
              id: 'appr_res_$approvalId',
              kind: ProcessStepKind.approval,
              status: decision == 'approved'
                  ? ProcessStepStatus.done
                  : ProcessStepStatus.denied,
              title: decision == 'approved' ? '已批准执行' : '已拒绝执行',
              createdAt: e.createdAt,
              approvalId: approvalId,
            ),
          );
        }
        break;
    }
  }

  final isRunning = isLastSegment && !hasTerminal && !state.isTerminal;
  final hasPendingApproval = isLastSegment && state.pendingApprovals.isNotEmpty;

  // Messages in this turn, sorted by first appearance time
  final turnMsgs = messageOrder
      .map((id) => messages[id]!)
      .toList()
    ..sort((a, b) => a.firstAt.compareTo(b.firstAt));

  final users = turnMsgs.where((m) => m.role == 'user').toList();
  final assistants = turnMsgs.where((m) => m.role == 'assistant').toList();

  final processSteps = <ProcessStep>[
    ...skillSteps,
    for (final tid in toolOrder)
      ProcessStep(
        id: tid,
        kind: ProcessStepKind.tool,
        status: toolStatus[tid] ?? ProcessStepStatus.pending,
        title: '工具 · ${toolTitles[tid] ?? tid}',
        detail: toolDetail[tid],
        createdAt: toolAt[tid] ?? 0,
        imagePath: toolImage[tid],
      ),
    ...approvalSteps,
  ];

  // Resolve message text: prefer reducer map, fall back to scanning this turn's events.
  String textFor(String id) {
    final fromState = state.messages[id];
    if (fromState != null && fromState.trim().isNotEmpty) return fromState;
    final buf = StringBuffer();
    for (final e in turnEvents) {
      if (e.type != 'message.delta' && e.type != 'message.started') continue;
      if (e.payload is! Map) continue;
      final p = Map<String, dynamic>.from(e.payload as Map);
      if (p['message_id']?.toString() != id) continue;
      final d = p['delta']?.toString() ?? '';
      if (d.isNotEmpty) buf.write(d);
    }
    return buf.toString();
  }

  final items = <TimelineItem>[];

  // 1) Users
  for (final m in users) {
    final text = textFor(m.id);
    if (text.trim().isEmpty) continue;
    items.add(
      TimelineUserMessage(
        messageId: m.id,
        text: text,
        createdAt: m.firstAt,
      ),
    );
  }

  // 2) Started — copy「已开始」; [live] only drives icon pulse while turn runs.
  if (startedAt != null) {
    items.add(TimelineMetaStarted(createdAt: startedAt, live: isRunning));
  }

  // 3) Process — only real skill / tool / approval steps from events
  if (processSteps.isNotEmpty) {
    final turnKey = startedAt?.toString() ??
        (processSteps.isNotEmpty
            ? processSteps.first.createdAt.toString()
            : 'unknown');
    items.add(
      TimelineProcess(
        steps: processSteps,
        isRunning: isRunning || hasPendingApproval,
        forceExpand: hasPendingApproval || isRunning,
        turnKey: turnKey,
      ),
    );
  }

  // 4) Reasoning — only from real reasoning.* events
  String reasoningTextFor(String id) {
    final fromState = state.reasoning[id];
    if (fromState != null && fromState.trim().isNotEmpty) return fromState;
    final buf = StringBuffer();
    for (final e in turnEvents) {
      if (e.type != 'reasoning.message.delta' || e.payload is! Map) continue;
      final p = Map<String, dynamic>.from(e.payload as Map);
      if (p['message_id']?.toString() != id) continue;
      final d = p['delta']?.toString() ?? '';
      if (d.isNotEmpty) buf.write(d);
    }
    return buf.toString();
  }

  for (final rid in reasoningIds) {
    final text = reasoningTextFor(rid);
    final done = reasoningCompleted[rid] == true;
    // Show while streaming even if first chunks are empty after started.
    if (text.trim().isEmpty && done) continue;
    if (text.trim().isEmpty && !isRunning) continue;
    items.add(
      TimelineReasoning(
        messageId: rid,
        text: text.isEmpty ? '…' : text,
        createdAt: reasoningFirstAt[rid] ?? startedAt ?? 0,
        streaming: !done && isRunning,
      ),
    );
  }

  // 5) Assistants — skip empty shells (no content yet)
  for (final m in assistants) {
    final text = textFor(m.id);
    if (text.trim().isEmpty) continue;
    items.add(
      TimelineAssistantMessage(
        messageId: m.id,
        text: text,
        createdAt: m.firstAt,
        streaming: !m.completed && isRunning,
      ),
    );
  }

  // 6) Terminal for THIS turn only
  if (failError != null && completedAt != null) {
    items.add(TimelineMetaFailed(createdAt: completedAt, error: failError));
  } else if (hasTerminal && completedAt != null && failError == null) {
    final dur = startedAt != null ? completedAt - startedAt : null;
    items.add(
      TimelineMetaCompleted(createdAt: completedAt, durationMs: dur),
    );
  }

  return items;
}
