import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/agent_client/event_reducer.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/features/runs/widgets/run_trace_inspector.dart';
import 'package:zora_flutter/features/runs/widgets/trace_builder.dart';
import 'package:zora_flutter/theme.dart';

void main() {
  RunTimelineState reduceAll(List<ZoraEvent> events) {
    const reducer = EventReducer();
    var state = const RunTimelineState();
    for (final e in events) {
      state = reducer.reduceTimeline(state, e) ?? state;
    }
    return state;
  }

  test('buildRunTrace merges step, model, tool, approval and computes metrics', () {
    final state = reduceAll([
      ZoraEvent(
        eventId: 'evt_run',
        type: 'run.started',
        runId: 'run_1',
        seq: 1,
        createdAt: 1000,
        source: 'system',
        scope: 'local',
        traceId: 'tr_abc123',
        payload: {'status': 'running'},
      ),
      ZoraEvent(
        eventId: 'evt_step_1',
        type: 'step.started',
        runId: 'run_1',
        seq: 2,
        createdAt: 1010,
        source: 'system',
        scope: 'local',
        traceId: 'tr_abc123',
        parentEventId: 'evt_run',
        payload: {'step_name': 'task_route', 'step_id': 'route'},
      ),
      ZoraEvent(
        eventId: 'evt_step_2',
        type: 'step.finished',
        runId: 'run_1',
        seq: 3,
        createdAt: 1022,
        source: 'system',
        scope: 'local',
        traceId: 'tr_abc123',
        parentEventId: 'evt_step_1',
        payload: {
          'step_name': 'task_route',
          'step_id': 'route',
          'complexity': 'complex',
          'thinking': 'medium',
          'duration_ms': 12,
        },
      ),
      ZoraEvent(
        eventId: 'evt_m_start',
        type: 'model.started',
        runId: 'run_1',
        seq: 4,
        createdAt: 1030,
        source: 'model',
        scope: 'local',
        traceId: 'tr_abc123',
        parentEventId: 'evt_run',
        payload: {'model_id': 'gemini-2.5-pro', 'model_name': 'Gemini Pro', 'step': 1},
      ),
      ZoraEvent(
        eventId: 'evt_r_start',
        type: 'reasoning.started',
        runId: 'run_1',
        seq: 5,
        createdAt: 1060,
        source: 'agent',
        scope: 'local',
        traceId: 'tr_abc123',
        parentEventId: 'evt_m_start',
        payload: {'message_id': 'r1'},
      ),
      ZoraEvent(
        eventId: 'evt_r_end',
        type: 'reasoning.completed',
        runId: 'run_1',
        seq: 6,
        createdAt: 1120,
        source: 'agent',
        scope: 'local',
        traceId: 'tr_abc123',
        parentEventId: 'evt_m_start',
        payload: {'message_id': 'r1'},
      ),
      ZoraEvent(
        eventId: 'evt_m_end',
        type: 'model.completed',
        runId: 'run_1',
        seq: 7,
        createdAt: 1200,
        source: 'model',
        scope: 'local',
        traceId: 'tr_abc123',
        parentEventId: 'evt_m_start',
        payload: {
          'model_id': 'gemini-2.5-pro',
          'duration_ms': 170,
          'ttft_ms': 35,
          'outcome': 'tool_call',
        },
      ),
      ZoraEvent(
        eventId: 'evt_t_start',
        type: 'tool.started',
        runId: 'run_1',
        seq: 8,
        createdAt: 1210,
        source: 'tool',
        scope: 'local',
        traceId: 'tr_abc123',
        parentEventId: 'evt_run',
        payload: {'tool_call_id': 'tc_1', 'tool_name': 'file.read'},
      ),
      ZoraEvent(
        eventId: 'evt_t_end',
        type: 'tool.completed',
        runId: 'run_1',
        seq: 9,
        createdAt: 1265,
        source: 'tool',
        scope: 'local',
        traceId: 'tr_abc123',
        parentEventId: 'evt_t_start',
        payload: {'tool_call_id': 'tc_1', 'tool_name': 'file.read', 'duration_ms': 55},
      ),
      ZoraEvent(
        eventId: 'evt_done',
        type: 'run.completed',
        runId: 'run_1',
        seq: 10,
        createdAt: 1300,
        source: 'system',
        scope: 'local',
        traceId: 'tr_abc123',
        parentEventId: 'evt_run',
        payload: {'status': 'completed', 'duration_ms': 300},
      ),
    ]);

    final summary = buildRunTrace(state);
    expect(summary.traceId, 'tr_abc123');
    expect(summary.totalDurationMs, 300);
    expect(summary.ttftMs, 35);
    expect(summary.modelCalls, 1);
    expect(summary.toolCalls, 1);
    expect(summary.eventCount, 10);

    expect(summary.spans.map((s) => s.kind).toList(), [
      TraceSpanKind.run,
      TraceSpanKind.step,
      TraceSpanKind.model,
      TraceSpanKind.reasoning,
      TraceSpanKind.tool,
    ]);
    expect(summary.spans[1].durationMs, 12);
    expect(summary.spans[2].ttftMs, 35);
    expect(summary.spans[3].depth, 2);
    expect(summary.spans[4].durationMs, 55);
  });

  testWidgets('RunTraceInspector renders 280px sidebar cleanly and expands span details',
      (WidgetTester tester) async {
    const reducer = EventReducer();
    var state = const RunTimelineState();
    for (final e in [
      ZoraEvent(
        eventId: 'evt_run',
        type: 'run.started',
        runId: 'run_1',
        seq: 1,
        createdAt: 1000,
        source: 'system',
        scope: 'local',
        traceId: 'tr_ui_demo',
        payload: {'status': 'running'},
      ),
      ZoraEvent(
        eventId: 'evt_m1',
        type: 'model.started',
        runId: 'run_1',
        seq: 2,
        createdAt: 1020,
        source: 'model',
        scope: 'local',
        traceId: 'tr_ui_demo',
        parentEventId: 'evt_run',
        payload: {'model_name': 'Gemini Pro'},
      ),
      ZoraEvent(
        eventId: 'evt_m2',
        type: 'model.completed',
        runId: 'run_1',
        seq: 3,
        createdAt: 1180,
        source: 'model',
        scope: 'local',
        traceId: 'tr_ui_demo',
        parentEventId: 'evt_m1',
        payload: {'duration_ms': 160, 'ttft_ms': 42},
      ),
      ZoraEvent(
        eventId: 'evt_done',
        type: 'run.completed',
        runId: 'run_1',
        seq: 4,
        createdAt: 1200,
        source: 'system',
        scope: 'local',
        traceId: 'tr_ui_demo',
        parentEventId: 'evt_run',
        payload: {'status': 'completed', 'duration_ms': 200},
      ),
    ]) {
      state = reducer.reduceTimeline(state, e) ?? state;
    }

    await tester.pumpWidget(
      ShadApp(
        theme: ZoraTheme.lightTheme,
        darkTheme: ZoraTheme.darkTheme,
        home: Scaffold(
          body: SizedBox(
            width: 280,
            height: 700,
            child: RunTraceInspector(
              runId: 'run_1',
              timelineState: state,
              onClose: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('链路追踪'), findsOneWidget);
    expect(find.text('200ms'), findsNWidgets(2));
    expect(find.text('42ms'), findsOneWidget);
    expect(find.textContaining('Model · Gemini Pro'), findsOneWidget);

    await tester.tap(find.textContaining('Model · Gemini Pro'));
    await tester.pump();
    expect(find.textContaining('span: evt_m1'), findsOneWidget);
    expect(find.textContaining('parent: evt_run'), findsOneWidget);
  });

  testWidgets('RunTraceInspector displays context utilization bar, compaction and memory recall',
      (WidgetTester tester) async {
    const reducer = EventReducer();
    var state = const RunTimelineState();
    for (final e in [
      ZoraEvent(
        eventId: 'evt_run',
        type: 'run.started',
        runId: 'run_ctx',
        seq: 1,
        createdAt: 1000,
        source: 'system',
        scope: 'local',
        traceId: 'tr_ctx_1',
        payload: {'status': 'running'},
      ),
      ZoraEvent(
        eventId: 'evt_mem',
        type: 'memory.injected',
        runId: 'run_ctx',
        seq: 2,
        createdAt: 1005,
        source: 'system',
        scope: 'local',
        traceId: 'tr_ctx_1',
        parentEventId: 'evt_run',
        payload: {
          'memory_ids': ['mem_1', 'mem_2'],
          'kinds': ['preference', 'fact'],
        },
      ),
      ZoraEvent(
        eventId: 'evt_cmp',
        type: 'context.compacted',
        runId: 'run_ctx',
        seq: 3,
        createdAt: 1008,
        source: 'system',
        scope: 'local',
        traceId: 'tr_ctx_1',
        parentEventId: 'evt_run',
        payload: {
          'strategy': 'micro',
          'before_tokens': 24000,
          'after_tokens': 12000,
        },
      ),
      ZoraEvent(
        eventId: 'evt_asm',
        type: 'context.assembled',
        runId: 'run_ctx',
        seq: 4,
        createdAt: 1010,
        source: 'system',
        scope: 'local',
        traceId: 'tr_ctx_1',
        parentEventId: 'evt_run',
        payload: {
          'context_window': 32768,
          'estimated_tokens': 23000,
          'utilization': 0.7019,
        },
      ),
    ]) {
      state = reducer.reduceTimeline(state, e) ?? state;
    }

    final summary = buildRunTrace(state);
    expect(summary.contextTokens, 23000);
    expect(summary.contextWindow, 32768);
    expect(summary.compactionCount, 1);
    expect(summary.injectedMemoryCount, 2);

    await tester.pumpWidget(
      ShadApp(
        theme: ZoraTheme.lightTheme,
        darkTheme: ZoraTheme.darkTheme,
        home: Scaffold(
          body: SizedBox(
            width: 280,
            height: 700,
            child: RunTraceInspector(
              runId: 'run_ctx',
              timelineState: state,
              onClose: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Context 23k / 33k'), findsOneWidget);
    expect(find.text('70%'), findsOneWidget);
    expect(find.text('记忆命中 2'), findsOneWidget);
    expect(find.text('压缩 1 次'), findsOneWidget);
    expect(find.text('Memory Recalled (2)'), findsOneWidget);
    expect(find.text('Context · micro'), findsOneWidget);
  });
}
