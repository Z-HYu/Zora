/// 从 [RunTimelineState] 的原始事件流聚合成轻量链路追踪树/瀑布图模型。
///
/// 纯 Dart 实现（不依赖 Flutter UI），便于单元测试和跨组件复用。
library;

import 'package:i18n/i18n.dart';

import '../../../agent_client/event_reducer.dart';
import '../../../agent_client/models.dart';
import '../run_labels.dart';
import '../thread_timeline.dart';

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

  TraceSpan? _frozen;

  // Each status transition merges the confirming event. Other spans can share
  // the previously published, immutable payload even while text is streaming.
  void mergePayload(dynamic raw) {
    _frozen = null;
    if (raw is Map) {
      for (final entry in raw.entries) {
        payload[entry.key.toString()] = entry.value;
      }
    }
  }

  TraceSpan toSpan() {
    if (_frozen case final value?) return value;
    final dur =
        durationMs ??
        (endAt != null ? (endAt! - startAt).clamp(0, 1 << 30) : null);
    return _frozen = TraceSpan(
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

/// One-shot projection for reports and tests. Mounted inspectors keep their
/// own [RunTraceProjector] so a new token never scans the journal again.
RunTraceSummary buildRunTrace(
  RunTimelineState state, {
  AppLocalizations? strings,
}) => RunTraceProjector().project(state, strings: strings);

/// Retains indexes only for the displayed run. A history replacement, run
/// change or unrelated journal invalidates the accumulator as a unit.
final class RunTraceProjector {
  _TraceIndex _index = _TraceIndex(defaultStrings);
  List<ZoraEvent>? _previous;
  String? _runId;
  RunTraceSummary? _summary;

  RunTraceSummary project(RunTimelineState state, {AppLocalizations? strings}) {
    final l10n = strings ?? defaultStrings;
    if (_index.l10n.localeName != l10n.localeName) _previous = null;
    final id = state.displayRunId;
    final journal = state.events;
    final events = journal is ThreadEvents
        ? journal.turns.lastWhere(
            (part) => part.isNotEmpty && part.first.runId == id,
            orElse: () => const <ZoraEvent>[],
          )
        : journal;
    final previous = _previous;
    if (id == _runId && identical(previous, events)) return _summary!;
    final range = id == _runId && previous != null
        ? turnUpdateRange(events, previous)
        : null;
    if (range == null) _index = _TraceIndex(l10n);
    _runId = id;
    _previous = events;
    final end = range?.end ?? events.length;
    for (var i = range?.start ?? 0; i < end; i++) {
      final event = events[i];
      if (event.runId == id) _index.add(event);
    }
    // Saved parts still follow any newly inserted text in the public journal.
    if (end < events.length) _index.lastAt = events.last.createdAt;
    return _summary = _index.snapshot();
  }
}

final class _TraceIndex {
  _TraceIndex(this.l10n);

  final AppLocalizations l10n;
  int count = 0;
  int firstAt = 0;
  int lastAt = 0;
  String? latestTraceId;
  int? contextTokens;
  int? contextWindow;
  double? contextUtilization;
  int compactionCount = 0;
  final injectedMemoryIds = <String>[];
  final spans = <_SpanAcc>[];
  final byKey = <String, _SpanAcc>{};
  final byEventId = <String, _SpanAcc>{};
  _SpanAcc? _run;

  void register(String key, _SpanAcc acc, String eventId) {
    spans.add(acc);
    byKey[key] = acc;
    byEventId[eventId] = acc;
  }

  String _stepTitle(String name) => switch (name) {
    'task_route' => l10n.runTraceRoute,
    'step' => l10n.runStep,
    _ => l10n.runTraceStep(name),
  };

  void add(ZoraEvent e) {
    if (count++ == 0) firstAt = e.createdAt;
    lastAt = e.createdAt;
    final activeRunSpan = _run;
    if (e.traceId != null && e.traceId!.isNotEmpty) {
      latestTraceId = e.traceId;
    }
    final p = _asMap(e.payload);

    switch (e.type) {
      case 'run.started':
        final acc = _SpanAcc(
          id: e.eventId,
          parentId: e.parentEventId,
          traceId: e.traceId,
          kind: TraceSpanKind.run,
          name: l10n.runExecutionTurn,
          detail: e.traceId,
          status: TraceSpanStatus.running,
          startAt: e.createdAt,
          depth: 0,
        )..mergePayload({'event_id': e.eventId, ...p});
        _run = acc;
        register('run_${e.eventId}', acc, e.eventId);
        break;

      case 'run.status_changed':
        if (activeRunSpan != null) {
          activeRunSpan.status = switch (p['status']) {
            'running' => TraceSpanStatus.running,
            'paused' ||
            'waiting_for_approval' ||
            'waiting_for_user_input' => TraceSpanStatus.waiting,
            _ => activeRunSpan.status,
          };
          activeRunSpan.mergePayload(p);
        }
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
        final name = p['skill_name']?.toString() ?? l10n.runSkill;
        final score = p['match_score'];
        final acc =
            _SpanAcc(
                id: e.eventId,
                parentId: e.parentEventId ?? activeRunSpan?.id,
                traceId: e.traceId,
                kind: TraceSpanKind.skill,
                name: '${l10n.runSkill} · $name',
                detail: score != null
                    ? l10n.runMatch(score)
                    : p['reason']?.toString(),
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
        final key = 'step_$stepId';
        final acc = _SpanAcc(
          id: e.eventId,
          parentId: e.parentEventId ?? activeRunSpan?.id,
          traceId: e.traceId,
          kind: TraceSpanKind.step,
          name: _stepTitle(stepName),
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
            (stepId != null ? byKey['step_$stepId'] : null);
        final complexity = p['complexity']?.toString();
        final thinking = p['thinking']?.toString();
        final detailParts = <String>[
          if (p['execution_mode'] == 'local')
            l10n.runTraceLocal
          else if (p['execution_mode'] == 'hybrid')
            l10n.runTraceHybrid
          else if (complexity != null)
            l10n.taskComplexity(complexity),
          if (thinking != null) l10n.reasoningMode(thinking),
        ];
        if (existing != null) {
          existing.status = TraceSpanStatus.ok;
          existing.endAt = e.createdAt;
          existing.durationMs = _asInt(p['duration_ms']) ?? existing.durationMs;
          if (detailParts.isNotEmpty) existing.detail = detailParts.join(' · ');
          existing.mergePayload(p);
        } else {
          final acc =
              _SpanAcc(
                  id: e.eventId,
                  parentId: e.parentEventId ?? activeRunSpan?.id,
                  traceId: e.traceId,
                  kind: TraceSpanKind.step,
                  name: _stepTitle(stepName),
                  detail: detailParts.isNotEmpty
                      ? detailParts.join(' · ')
                      : null,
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
              ? l10n.runRoutingModel(modelLabel)
              : l10n.runTraceModel(modelLabel),
          detail: step != null ? l10n.runStepNumber(step) : null,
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
            existing.detail = l10n.runTraceFirstToken(
              l10n.runTimeMs(existing.ttftMs.toString()),
            );
          }
          existing.mergePayload(p);
        }
        break;

      case 'reasoning.started':
      case 'reasoning.encrypted':
        final rid = p['message_id']?.toString() ?? e.eventId;
        final key = 'reason_$rid';
        if (!byKey.containsKey(key)) {
          final parent = e.parentEventId != null
              ? byEventId[e.parentEventId!]
              : null;
          final acc = _SpanAcc(
            id: e.eventId,
            parentId: e.parentEventId ?? activeRunSpan?.id,
            traceId: e.traceId,
            kind: TraceSpanKind.reasoning,
            name: e.type == 'reasoning.encrypted'
                ? l10n.runReasoningEncrypted
                : l10n.runReasoningStream,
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
            name: '${l10n.runTool} · ${toolName ?? tcId}',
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
            existing.name = '${l10n.runTool} · $toolName';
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
            existing.name = '${l10n.runTool} · ${p['tool_name']}';
          }
          existing.mergePayload(p);
        } else {
          final toolName = p['tool_name']?.toString() ?? tcId ?? 'tool';
          final acc =
              _SpanAcc(
                  id: e.eventId,
                  parentId: e.parentEventId ?? activeRunSpan?.id,
                  traceId: e.traceId,
                  kind: TraceSpanKind.tool,
                  name: '${l10n.runTool} · $toolName',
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
          name: l10n.runTraceApproval,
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
          existing.status =
              e.type == 'approval.expired' ||
                  dec == 'denied' ||
                  dec == 'cancelled'
              ? TraceSpanStatus.denied
              : TraceSpanStatus.ok;
          existing.endAt = e.createdAt;
          existing.detail = switch (dec) {
            _ when e.type == 'approval.expired' => l10n.runExpired,
            'approved' => l10n.runApproved,
            'denied' => l10n.runDenied,
            'cancelled' => l10n.runCancelled,
            _ => dec ?? existing.detail,
          };
          existing.mergePayload(p);
        }
        break;

      case 'security.injection_hint':
      case 'policy.violation':
        final isViolation = e.type == 'policy.violation';
        final acc =
            _SpanAcc(
                id: e.eventId,
                parentId: e.parentEventId ?? activeRunSpan?.id,
                traceId: e.traceId,
                kind: TraceSpanKind.security,
                name: isViolation
                    ? l10n.runPolicyViolation
                    : l10n.runInjectionHint,
                detail:
                    p['message']?.toString() ??
                    (p['privacy_mode'] == null
                        ? null
                        : l10n.privacyLabel(p['privacy_mode'].toString())),
                status: isViolation
                    ? TraceSpanStatus.error
                    : TraceSpanStatus.waiting,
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
        final strat = l10n.compactStrategy(p['strategy']?.toString());
        final acc =
            _SpanAcc(
                id: e.eventId,
                parentId: e.parentEventId ?? activeRunSpan?.id,
                traceId: e.traceId,
                kind: TraceSpanKind.context,
                name: l10n.runTraceContextStrategy(strat),
                detail: l10n.runTraceTokens(beforeTok, afterTok),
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
            ? rawIds
                  .map((x) => x.toString())
                  .where((s) => s.isNotEmpty)
                  .toList()
            : const <String>[];
        for (final id in ids) {
          if (!injectedMemoryIds.contains(id)) {
            injectedMemoryIds.add(id);
          }
        }
        final acc =
            _SpanAcc(
                id: e.eventId,
                parentId: e.parentEventId ?? activeRunSpan?.id,
                traceId: e.traceId,
                kind: TraceSpanKind.memory,
                name: l10n.runTraceMemory(ids.length),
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

  RunTraceSummary snapshot() {
    if (count == 0) {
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

    final built = spans.map((s) => s.toSpan()).toList(growable: false);
    final minStart = built.isEmpty
        ? firstAt
        : built.map((s) => s.startAt).reduce((a, b) => a < b ? a : b);
    final maxEnd = built.isEmpty
        ? lastAt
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
      eventCount: count,
      windowStartAt: minStart,
      windowEndAt: maxEnd > minStart ? maxEnd : minStart + 1,
      contextTokens: contextTokens,
      contextWindow: contextWindow,
      contextUtilization: contextUtilization,
      compactionCount: compactionCount,
      injectedMemoryCount: injectedMemoryIds.length,
      injectedMemoryIds: List<String>.unmodifiable(injectedMemoryIds),
      spans: List.unmodifiable(built),
    );
  }
}
