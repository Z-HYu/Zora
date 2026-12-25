import 'package:flutter/material.dart';
import 'package:flutter_smooth_markdown/flutter_smooth_markdown.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/runs/run_repository.dart';
import 'package:zora_flutter/features/runs/run_view_model.dart';
import 'package:zora_flutter/features/runs/widgets/run_timeline.dart';
import 'package:zora_flutter/theme.dart';

void main() {
  testWidgets('RunTimeline stream rendering via RunViewModel + EventReducer',
      (WidgetTester tester) async {
    final vm = RunViewModel(repository: RunRepository(client: AgentClient()))..start();

    await tester.pumpWidget(
      ShadApp(
        theme: ZoraTheme.lightTheme,
        darkTheme: ZoraTheme.darkTheme,
        themeMode: ThemeMode.dark,
        home: Scaffold(
          body: RunTimeline(
            filterThreadId: 'test_thread',
            viewModel: vm,
          ),
        ),
      ),
    );

    expect(find.textContaining('等待运行事件'), findsOneWidget);

    final now = DateTime.now().millisecondsSinceEpoch;

    AgentClient().eventController.add(
      ZoraEvent(
        eventId: 'evt_1',
        type: 'run.started',
        runId: 'test_run',
        runSeq: 1,
        threadId: 'test_thread',
        seq: 1,
        createdAt: now,
        source: 'agent',
        scope: 'local',
        payload: {},
      ),
    );
    await tester.pump();

    expect(find.textContaining('已开始'), findsOneWidget);

    AgentClient().eventController.add(
      ZoraEvent(
        eventId: 'evt_2',
        type: 'message.delta',
        runId: 'test_run',
        runSeq: 1,
        threadId: 'test_thread',
        seq: 2,
        createdAt: now + 100,
        source: 'agent',
        scope: 'local',
        payload: {
          'message_id': 'msg_1',
          'delta': 'Hello',
          'role': 'assistant',
        },
      ),
    );
    await tester.pump();

    expect(find.byType(SmoothMarkdown), findsOneWidget);
    expect(find.textContaining('Hello'), findsOneWidget);

    AgentClient().eventController.add(
      ZoraEvent(
        eventId: 'evt_3',
        type: 'message.delta',
        runId: 'test_run',
        runSeq: 1,
        threadId: 'test_thread',
        seq: 3,
        createdAt: now + 200,
        source: 'agent',
        scope: 'local',
        payload: {
          'message_id': 'msg_1',
          'delta': ' **world**',
          'role': 'assistant',
        },
      ),
    );
    await tester.pump();

    expect(find.byType(SmoothMarkdown), findsOneWidget);
    expect(find.textContaining('world'), findsOneWidget);

    // Unmount animated timeline (cancel enter timers / tickers) before end.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 500));
    vm.dispose();
  });

  test('EventReducer accumulates message deltas and dedupes', () {
    const reducer = EventReducer();
    var state = const RunTimelineState();

    final e1 = ZoraEvent(
      eventId: 'a',
      type: 'message.delta',
      runId: 'r1',
      seq: 1,
      createdAt: 1,
      source: 'agent',
      scope: 'local',
      payload: {'message_id': 'm1', 'delta': 'Hi'},
    );
    state = reducer.reduceTimeline(state, e1)!;
    expect(state.messages['m1'], 'Hi');

    final dup = reducer.reduceTimeline(state, e1);
    expect(dup, isNull);

    final e2 = ZoraEvent(
      eventId: 'b',
      type: 'message.delta',
      runId: 'r1',
      seq: 2,
      createdAt: 2,
      source: 'agent',
      scope: 'local',
      payload: {'message_id': 'm1', 'delta': ' there'},
    );
    state = reducer.reduceTimeline(state, e2)!;
    expect(state.messages['m1'], 'Hi there');
  });
}
