/// 从 [RunTimelineState] 的原始事件流聚合成轻量链路追踪树/瀑布图模型。
///
/// 纯 Dart 实现（不依赖 Flutter UI），便于单元测试和跨组件复用。
library;

import '../../../agent_client/event_reducer.dart';
import '../../../agent_client/models.dart';

enum TraceSpanKind {
  run,
  step,
  skill,
  context,
  memory,
  model,
  reasoning,
  tool,
  approval,
  security,
}

enum TraceSpanStatus { running, ok, error, denied, waiting }

class TraceSpan {
  final String id;
  final String? parentId;
  final String? traceId;
  final TraceSpanKind kind;
  final String name;
  final String? detail;
  final TraceSpanStatus status;
  final int startAt;
  final int? endAt;
  final int? durationMs;
  final int? ttftMs;
  final int depth;
  final Map<String, dynamic> payload;

  const TraceSpan({
    required this.id,
    this.parentId,
    this.traceId,
    required this.kind,
    required this.name,
    this.detail,
    required this.status,
    required this.startAt,
    this.endAt,
    this.durationMs,
    this.ttftMs,
    this.depth = 0,
    this.payload = const {},
  });

  int get effectiveDurationMs =>
      durationMs ?? (endAt != null ? (endAt! - startAt).clamp(0, 1 << 30) : 0);
}

class RunTraceSummary {
  final String? traceId;
  final int? totalDurationMs;
  final int? ttftMs;
  final int modelCalls;
  final int toolCalls;
  final int eventCount;
  final int windowStartAt;
  final int windowEndAt;
  final int? contextTokens;
  final int? contextWindow;
  final double? contextUtilization;
  final int compactionCount;
  final int injectedMemoryCount;
  final List<String> injectedMemoryIds;
  final List<TraceSpan> spans;

  const RunTraceSummary({
    required this.traceId,
    required this.totalDurationMs,
    required this.ttftMs,
    required this.modelCalls,
    required this.toolCalls,
    required this.eventCount,
    required this.windowStartAt,
    required this.windowEndAt,
    this.contextTokens,
    this.contextWindow,
    this.contextUtilization,
    this.compactionCount = 0,
    this.injectedMemoryCount = 0,
    this.injectedMemoryIds = const [],
    required this.spans,
  });

  bool get isEmpty => spans.isEmpty && eventCount == 0;
}

class _SpanAcc {
  final String id;
  String? parentId;
  String? traceId;
  final TraceSpanKind kind;
  String name;
  String? detail;
  TraceSpanStatus status;
  int startAt;
  int? endAt;
  int? durationMs;
  int? ttftMs;
  final int depth;
  final Map<String, dynamic> payload = <String, dynamic>{};

  _SpanAcc({
    required this.id,
    this.parentId,
    this.traceId,
    required this.kind,
    required this.name,
    this.detail,
    required this.status,
    required this.startAt,
    this.depth = 1,
  });

  void mergePayload(dynamic raw) {
    if (raw is Map) {
      for (final entry in raw.entries) {
        payload[entry.key.toString()] = entry.value;
      }
    }
  }

  TraceSpan toSpan() {
    final dur = durationMs ??
        (endAt != null ? (endAt! - startAt).clamp(0, 1 << 30) : null);
    return TraceSpan(
      id: id,
      parentId: parentId,
      traceId: traceId,
      kind: kind,
      name: name,
      detail: detail,
      status: status,
      startAt: startAt,
      endAt: endAt,
      durationMs: dur,
      ttftMs: ttftMs,
      depth: depth,
      payload: Map<String, dynamic>.unmodifiable(payload),
    );
  }
}

int? _asInt(dynamic v) => v is num ? v.toInt() : null;

Map<String, dynamic> _asMap(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : const <String, dynamic>{};

RunTraceSummary buildRunTrace(RunTimelineState state) {
  if (state.events.isEmpty) {
    return const RunTraceSummary(
      traceId: null,
      totalDurationMs: null,
      ttftMs: null,
      modelCalls: 0,
      toolCalls: 0,
      eventCount: 0,
      windowStartAt: 0,
      windowEndAt: 0,
      spans: [],
    );
  }

  final ordered = List<ZoraEvent>.from(state.events)
    ..sort((a, b) => a.seq.compareTo(b.seq));

  String? latestTraceId;
  int? contextTokens;
  int? contextWindow;
  double? contextUtilization;
  int compactionCount = 0;
  final injectedMemoryIds = <String>[];
  final spans = <_SpanAcc>[];
  final byKey = <String, _SpanAcc>{};
  final byEventId = <String, _SpanAcc>{};
  _SpanAcc? activeRunSpan;
  int runCounter = 0;

  void register(String key, _SpanAcc acc, String eventId) {
    spans.add(acc);
    byKey[key] = acc;
    byEventId[eventId] = acc;
  }

  for (final e in ordered) {
    if (e.traceId != null && e.traceId!.isNotEmpty) {
      latestTraceId = e.traceId;
    }
    final p = _asMap(e.payload);

    switch (e.type) {
      case 'run.started':
        runCounter += 1;
        final acc = _SpanAcc(
          id: e.eventId,
          parentId: e.parentEventId,
          traceId: e.traceId,
          kind: TraceSpanKind.run,
          name: runCounter == 1 ? 'Run Turn' : 'Run Turn #$runCounter',
          detail: e.traceId,
          status: TraceSpanStatus.running,
          startAt: e.createdAt,
          depth: 0,
        )..mergePayload({'event_id': e.eventId, ...p});
        activeRunSpan = acc;
        register('run_${e.eventId}', acc, e.eventId);
        break;

      case 'run.paused':
        if (activeRunSpan != null) {
          activeRunSpan.status = TraceSpanStatus.waiting;
          activeRunSpan.mergePayload(p);
        }
        break;

      case 'run.resumed':
        if (activeRunSpan != null) {
          activeRunSpan.status = TraceSpanStatus.running;
          activeRunSpan.mergePayload(p);
        }
        break;

      case 'run.completed':
        if (activeRunSpan != null) {
          activeRunSpan.status = TraceSpanStatus.ok;
          activeRunSpan.endAt = e.createdAt;
          activeRunSpan.durationMs =
              _asInt(p['duration_ms']) ?? activeRunSpan.durationMs;
          activeRunSpan.mergePayload(p);
        }
        break;

      case 'run.failed':
        if (activeRunSpan != null) {
          activeRunSpan.status = TraceSpanStatus.error;
          activeRunSpan.endAt = e.createdAt;
          activeRunSpan.durationMs =
              _asInt(p['duration_ms']) ?? activeRunSpan.durationMs;
          activeRunSpan.detail = p['error']?.toString() ?? activeRunSpan.detail;
          activeRunSpan.mergePayload(p);
        }
        break;

      case 'run.cancelled':
        if (activeRunSpan != null) {
          activeRunSpan.status = TraceSpanStatus.denied;
          activeRunSpan.endAt = e.createdAt;
          activeRunSpan.durationMs =
              _asInt(p['duration_ms']) ?? activeRunSpan.durationMs;
          activeRunSpan.mergePayload(p);
        }
        break;

      case 'skill.activated':
        final name = p['skill_name']?.toString() ?? 'Skill';
        final score = p['match_score'];
        final acc = _SpanAcc(
          id: e.eventId,
          parentId: e.parentEventId ?? activeRunSpan?.id,
          traceId: e.traceId,
          kind: TraceSpanKind.skill,
          name: 'Skill · $name',
          detail: score != null ? '匹配 $score%' : p['reason']?.toString(),
          status: TraceSpanStatus.ok,
          startAt: e.createdAt,
          depth: 1,
        )
          ..endAt = e.createdAt
          ..durationMs = 0
          ..mergePayload(p);
        register('skill_${e.eventId}', acc, e.eventId);
        break;

      case 'step.started':
        final stepName = p['step_name']?.toString() ?? 'step';
        final stepId = p['step_id']?.toString() ?? e.eventId;
        final key = 'step_${runCounter}_$stepId';
        final acc = _SpanAcc(
          id: e.eventId,
          parentId: e.parentEventId ?? activeRunSpan?.id,
          traceId: e.traceId,
          kind: TraceSpanKind.step,
          name: stepName == 'task_route' ? 'Route · 任务路由' : 'Step · $stepName',
          status: TraceSpanStatus.running,
          startAt: e.createdAt,
          depth: 1,
        )..mergePayload(p);
        register(key, acc, e.eventId);
        break;

      case 'step.finished':
        final stepName = p['step_name']?.toString() ?? 'step';
        final stepId = p['step_id']?.toString();
        final existing =
            (e.parentEventId != null ? byEventId[e.parentEventId!] : null) ??
            (stepId != null ? byKey['step_${runCounter}_$stepId'] : null);
        final complexity = p['complexity']?.toString();
        final thinking = p['thinking']?.toString();
        final detailParts = <String>[
          if (p['execution_mode'] == 'local')
            '本地执行'
          else if (p['execution_mode'] == 'hybrid')
            '模型路由 · 本地执行'
          else
            ?complexity,
          if (thinking != null) 'thinking:$thinking',
        ];
        if (existing != null) {
          existing.status = TraceSpanStatus.ok;
          existing.endAt = e.createdAt;
          existing.durationMs = _asInt(p['duration_ms']) ?? existing.durationMs;
          if (detailParts.isNotEmpty) existing.detail = detailParts.join(' · ');
          existing.mergePayload(p);
        } else {
          final acc = _SpanAcc(
            id: e.eventId,
            parentId: e.parentEventId ?? activeRunSpan?.id,
            traceId: e.traceId,
            kind: TraceSpanKind.step,
            name: stepName == 'task_route' ? 'Route · 任务路由' : 'Step · $stepName',
            detail: detailParts.isNotEmpty ? detailParts.join(' · ') : null,
            status: TraceSpanStatus.ok,
            startAt: e.createdAt,
            depth: 1,
          )
            ..endAt = e.createdAt
            ..durationMs = _asInt(p['duration_ms'])
            ..mergePayload(p);
          register('step_fin_${e.eventId}', acc, e.eventId);
        }
        break;

      case 'model.started':
        final modelLabel =
            (p['model_name'] ?? p['model_id'])?.toString() ?? 'LLM';
        final step = p['step'];
        final acc = _SpanAcc(
          id: e.eventId,
          parentId: e.parentEventId ?? activeRunSpan?.id,
          traceId: e.traceId,
          kind: TraceSpanKind.model,
          name: p['purpose'] == 'routing'
              ? '路由模型 · $modelLabel'
              : 'Model · $modelLabel',
          detail: step != null ? 'Step $step' : null,
          status: TraceSpanStatus.running,
          startAt: e.createdAt,
          depth: 1,
        )..mergePayload(p);
        register('model_${e.eventId}', acc, e.eventId);
        break;

      case 'model.completed':
      case 'model.failed':
        final existing =
            (e.parentEventId != null ? byEventId[e.parentEventId!] : null) ??
            spans.where((s) => s.kind == TraceSpanKind.model).lastOrNull;
        final isErr = e.type == 'model.failed';
        if (existing != null) {
          existing.status = isErr ? TraceSpanStatus.error : TraceSpanStatus.ok;
          existing.endAt = e.createdAt;
          existing.durationMs = _asInt(p['duration_ms']) ?? existing.durationMs;
          existing.ttftMs = _asInt(p['ttft_ms']) ?? existing.ttftMs;
          if (isErr && p['error'] != null) {
            existing.detail = p['error'].toString();
          } else if (existing.ttftMs != null) {
            existing.detail = 'TTFT ${existing.ttftMs}ms';
          }
          existing.mergePayload(p);
        }
        break;

      case 'reasoning.started':
      case 'reasoning.encrypted':
        final rid = p['message_id']?.toString() ?? e.eventId;
        final key = 'reason_$rid';
        if (!byKey.containsKey(key)) {
          final parent =
              e.parentEventId != null ? byEventId[e.parentEventId!] : null;
          final acc = _SpanAcc(
            id: e.eventId,
            parentId: e.parentEventId ?? activeRunSpan?.id,
            traceId: e.traceId,
            kind: TraceSpanKind.reasoning,
            name: e.type == 'reasoning.encrypted'
                ? 'Reasoning (Encrypted)'
                : 'Reasoning Stream',
            status: e.type == 'reasoning.encrypted'
                ? TraceSpanStatus.ok
                : TraceSpanStatus.running,
            startAt: e.createdAt,
            depth: parent?.kind == TraceSpanKind.model ? 2 : 1,
          )..mergePayload(p);
          if (e.type == 'reasoning.encrypted') {
            acc.endAt = e.createdAt;
          }
          register(key, acc, e.eventId);
        }
        break;

      case 'reasoning.completed':
        final rid = p['message_id']?.toString();
        final existing = rid != null
            ? byKey['reason_$rid']
            : spans.where((s) => s.kind == TraceSpanKind.reasoning).lastOrNull;
        if (existing != null) {
          existing.status = TraceSpanStatus.ok;
          existing.endAt = e.createdAt;
          existing.mergePayload(p);
        }
        break;

      case 'tool.requested':
      case 'tool.started':
        final tcId = p['tool_call_id']?.toString() ?? e.eventId;
        final key = 'tool_$tcId';
        final existing = byKey[key];
        final toolName = p['tool_name']?.toString();
        if (existing == null) {
          final acc = _SpanAcc(
            id: e.eventId,
            parentId: e.parentEventId ?? activeRunSpan?.id,
            traceId: e.traceId,
            kind: TraceSpanKind.tool,
            name: 'Tool · ${toolName ?? tcId}',
            detail: p['risk']?.toString(),
            status: e.type == 'tool.requested' && p['requires_approval'] == true
                ? TraceSpanStatus.waiting
                : TraceSpanStatus.running,
            startAt: e.createdAt,
            depth: 1,
          )..mergePayload(p);
          register(key, acc, e.eventId);
        } else {
          if (toolName != null && toolName.isNotEmpty) {
            existing.name = 'Tool · $toolName';
          }
          if (e.type == 'tool.started') {
            existing.status = TraceSpanStatus.running;
            existing.startAt = e.createdAt;
          }
          existing.mergePayload(p);
        }
        break;

      case 'tool.completed':
      case 'tool.failed':
      case 'tool.denied':
        final tcId = p['tool_call_id']?.toString();
        final existing =
            (tcId != null ? byKey['tool_$tcId'] : null) ??
            (e.parentEventId != null ? byEventId[e.parentEventId!] : null);
        final nextStatus = switch (e.type) {
          'tool.completed' => TraceSpanStatus.ok,
          'tool.denied' => TraceSpanStatus.denied,
          _ => TraceSpanStatus.error,
        };
        if (existing != null) {
          existing.status = nextStatus;
          existing.endAt = e.createdAt;
          existing.durationMs = _asInt(p['duration_ms']) ?? existing.durationMs;
          if (p['tool_name'] != null) {
            existing.name = 'Tool · ${p['tool_name']}';
          }
          existing.mergePayload(p);
        } else {
          final toolName = p['tool_name']?.toString() ?? tcId ?? 'tool';
          final acc = _SpanAcc(
            id: e.eventId,
            parentId: e.parentEventId ?? activeRunSpan?.id,
            traceId: e.traceId,
            kind: TraceSpanKind.tool,
            name: 'Tool · $toolName',
            status: nextStatus,
            startAt: e.createdAt,
            depth: 1,
          )
            ..endAt = e.createdAt
            ..durationMs = _asInt(p['duration_ms'])
            ..mergePayload(p);
          register('tool_${tcId ?? e.eventId}', acc, e.eventId);
        }
        break;

      case 'approval.requested':
        final apId = p['approval_id']?.toString() ?? e.eventId;
        final acc = _SpanAcc(
          id: e.eventId,
          parentId: e.parentEventId ?? activeRunSpan?.id,
          traceId: e.traceId,
          kind: TraceSpanKind.approval,
          name: 'HITL · 人工审批',
          detail: p['summary']?.toString(),
          status: TraceSpanStatus.waiting,
          startAt: e.createdAt,
          depth: 1,
        )..mergePayload(p);
        register('appr_$apId', acc, e.eventId);
        break;

      case 'approval.resolved':
      case 'approval.expired':
        final apId = p['approval_id']?.toString();
        final existing = apId != null ? byKey['appr_$apId'] : null;
        if (existing != null) {
          final dec = p['decision']?.toString();
          existing.status = e.type == 'approval.expired' || dec == 'denied'
              ? TraceSpanStatus.denied
              : TraceSpanStatus.ok;
          existing.endAt = e.createdAt;
          if (dec != null) existing.detail = dec;
          existing.mergePayload(p);
        }
        break;

      case 'security.injection_hint':
      case 'policy.violation':
        final isViolation = e.type == 'policy.violation';
        final acc = _SpanAcc(
          id: e.eventId,
          parentId: e.parentEventId ?? activeRunSpan?.id,
          traceId: e.traceId,
          kind: TraceSpanKind.security,
          name: isViolation ? 'Policy Violation' : 'Injection Hint',
          detail: (p['message'] ?? p['privacy_mode'] ?? 'security')?.toString(),
          status: isViolation ? TraceSpanStatus.error : TraceSpanStatus.waiting,
          startAt: e.createdAt,
          depth: 1,
        )
          ..endAt = e.createdAt
          ..durationMs = 0
          ..mergePayload(p);
        register('sec_${e.eventId}', acc, e.eventId);
        break;

      case 'context.assembled':
        contextTokens = _asInt(p['estimated_tokens']) ?? contextTokens;
        contextWindow = _asInt(p['context_window']) ?? contextWindow;
        final utilRaw = p['utilization'];
        if (utilRaw is num) {
          contextUtilization = utilRaw.toDouble().clamp(0.0, 1.0);
        }
        break;

      case 'context.compacted':
        compactionCount += 1;
        final beforeTok = _asInt(p['before_tokens']) ?? 0;
        final afterTok = _asInt(p['after_tokens']) ?? 0;
        final strat = p['strategy']?.toString() ?? 'compacted';
        final acc = _SpanAcc(
          id: e.eventId,
          parentId: e.parentEventId ?? activeRunSpan?.id,
          traceId: e.traceId,
          kind: TraceSpanKind.context,
          name: 'Context · $strat',
          detail: '$beforeTok → $afterTok tok',
          status: TraceSpanStatus.ok,
          startAt: e.createdAt,
          depth: 1,
        )
          ..endAt = e.createdAt
          ..durationMs = 0
          ..mergePayload(p);
        register('ctx_${e.eventId}', acc, e.eventId);
        break;

      case 'memory.injected':
        final rawIds = p['memory_ids'];
        final ids = rawIds is List
            ? rawIds.map((x) => x.toString()).where((s) => s.isNotEmpty).toList()
            : const <String>[];
        for (final id in ids) {
          if (!injectedMemoryIds.contains(id)) {
            injectedMemoryIds.add(id);
          }
        }
        final acc = _SpanAcc(
          id: e.eventId,
          parentId: e.parentEventId ?? activeRunSpan?.id,
          traceId: e.traceId,
          kind: TraceSpanKind.memory,
          name: 'Memory Recalled (${ids.length})',
          detail: ids.take(3).join(', '),
          status: TraceSpanStatus.ok,
          startAt: e.createdAt,
          depth: 1,
        )
          ..endAt = e.createdAt
          ..durationMs = 0
          ..mergePayload(p);
        register('mem_${e.eventId}', acc, e.eventId);
        break;
    }
  }

  final built = spans.map((s) => s.toSpan()).toList(growable: false);
  final minStart = built.isEmpty
      ? ordered.first.createdAt
      : built.map((s) => s.startAt).reduce((a, b) => a < b ? a : b);
  final maxEnd = built.isEmpty
      ? ordered.last.createdAt
      : built
            .map((s) => s.endAt ?? (s.startAt + s.effectiveDurationMs))
            .reduce((a, b) => a > b ? a : b);

  final lastRun = built.where((s) => s.kind == TraceSpanKind.run).lastOrNull;
  final totalDurationMs =
      lastRun?.durationMs ?? (maxEnd >= minStart ? maxEnd - minStart : null);
  final lastTtft = built
      .where((s) => s.kind == TraceSpanKind.model && s.ttftMs != null)
      .lastOrNull
      ?.ttftMs;

  return RunTraceSummary(
    traceId: latestTraceId,
    totalDurationMs: totalDurationMs,
    ttftMs: lastTtft,
    modelCalls: built.where((s) => s.kind == TraceSpanKind.model).length,
    toolCalls: built.where((s) => s.kind == TraceSpanKind.tool).length,
    eventCount: ordered.length,
    windowStartAt: minStart,
    windowEndAt: maxEnd > minStart ? maxEnd : minStart + 1,
    contextTokens: contextTokens,
    contextWindow: contextWindow,
    contextUtilization: contextUtilization,
    compactionCount: compactionCount,
    injectedMemoryCount: injectedMemoryIds.length,
    injectedMemoryIds: List<String>.unmodifiable(injectedMemoryIds),
    spans: built,
  );
}
