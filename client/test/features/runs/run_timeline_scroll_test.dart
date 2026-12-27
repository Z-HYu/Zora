import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/runs/widgets/run_timeline.dart';
import 'package:zora_flutter/theme.dart';

import '../../support/fake_agent_transport.dart';
import '../../support/test_run_actions.dart';

class _TimelineModel extends TestRunActions {
  _TimelineModel() : super(customTimeline: true);

  RunTimelineState state = const RunTimelineState();

  @override
  RunTimelineState timelineFor(String runId) => state;

  void emit(String type, Map<String, dynamic> payload, {bool replay = false}) {
    final seq = state.events.length + 1;
    state = const EventReducer().reduceTimeline(
      state,
      ZoraEvent(
        eventId: 'e$seq',
        runId: 'r',
        type: type,
        seq: seq,
        createdAt: seq,
        source: 'agent',
        scope: 'local',
        isReplay: replay,
        payload: payload,
      ),
    )!;
    updateFixture();
  }

  void append(int paragraphs, {bool replay = false}) {
    emit('message.delta', {
      'message_id': 'a',
      'role': 'assistant',
      'delta': 'Streaming text.\n\n' * paragraphs,
    }, replay: replay);
  }
}

void main() {
  late _TimelineModel model;
  final list = find.byType(CustomScrollView);
  ScrollPosition position(WidgetTester tester) =>
      tester.widget<CustomScrollView>(list).controller!.position;

  setUp(() => model = _TimelineModel());
  tearDown(() => model.dispose());

  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(
      ShadApp(
        theme: ZoraTheme.lightTheme,
        home: Scaffold(
          body: SizedBox(
            width: 480,
            height: 240,
            child: model.wrap(const RunTimeline(filterThreadId: 'r')),
          ),
        ),
      ),
    );
  }

  testWidgets(
    'prepending an older page keeps the first visible turn in place',
    (tester) async {
      final client = FakeAgentTransport()..connect();
      final actions = TestRunActions(transport: client)
        ..start()
        ..selectThread('thread');
      addTearDown(client.dispose);
      addTearDown(actions.dispose);
      void page(int first, bool more) {
        client.emit(
          ZoraEvent(
            eventId: 'p$first',
            type: 'thread.messages_response',
            seq: 0,
            createdAt: 1,
            source: 'system',
            scope: 'local',
            payload: {
              'thread_id': 'thread',
              'command_id': client.messageCommandIds['thread'],
              'has_more': more,
              if (more) 'next_before_id': 'm$first',
              'messages': [
                for (var i = first; i < first + 10; i++)
                  {
                    'thread_id': 'thread',
                    'run_id': 'r$i',
                    'run_seq': i,
                    'id': 'm$i',
                    'role': 'user',
                    'created_at': i,
                    'content_json': [
                      {'id': 'm$i', 'role': 'user', 'content': 'Turn #$i'},
                    ],
                  },
              ],
            },
          ),
        );
      }

      page(11, true);
      await tester.pumpWidget(
        actions.wrap(
          ShadApp(
            theme: ZoraTheme.lightTheme,
            home: const Scaffold(
              body: SizedBox(
                height: 260,
                child: RunTimeline(filterThreadId: 'thread'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final scroll = position(tester);
      scroll.jumpTo(scroll.minScrollExtent);
      await tester.pumpAndSettle();
      final first = find.text('Turn #11');
      final origin = tester.getTopLeft(first);
      await tester.tap(find.text('加载更早的消息'));
      await tester.pump();
      page(1, false);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(first).dy, closeTo(origin.dy, 1));
      expect(scroll.extentBefore, greaterThan(200));
      scroll.jumpTo(scroll.minScrollExtent);
      await tester.pumpAndSettle();
      expect(find.text('Turn #1'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  // The streaming cursor animates continuously, so advance only the size transition.
  Future<void> layout(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> wheel(WidgetTester tester, double dy) async {
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(list),
        scrollDelta: Offset(0, dy),
      ),
    );
    await tester.pump();
  }

  Future<void> startStream(WidgetTester tester) async {
    await mount(tester);
    model.append(20, replay: true);
    await layout(tester);
    expect(position(tester).pixels, greaterThan(200));
    expect(position(tester).extentAfter, 0);
  }

  testWidgets(
    'the bottom follows text reflow, including the last animated frame',
    (tester) async {
      await startStream(tester);
      final before = position(tester).pixels;
      model.append(8);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 75));
      expect(position(tester).extentAfter, 0);
      await tester.pump(const Duration(milliseconds: 160));
      expect(position(tester).pixels, greaterThan(before));
      expect(position(tester).extentAfter, 0);
    },
  );

  testWidgets(
    'rapid deltas grow past the viewport and stay pinned through completion',
    (tester) async {
      await mount(tester);
      model.append(1);
      await layout(tester);
      expect(position(tester).maxScrollExtent, 0);
      for (var i = 0; i < 20; i++) {
        model.append(1);
        await tester.pump(const Duration(milliseconds: 32));
        expect(position(tester).extentAfter, 0);
      }
      await layout(tester);
      expect(position(tester).pixels, greaterThan(200));
      model.emit('message.completed', {'message_id': 'a', 'role': 'assistant'});
      model.emit('run.completed', {'status': 'completed'});
      await layout(tester);
      expect(position(tester).extentAfter, 0);
    },
  );

  testWidgets(
    'a small wheel scroll stops following until the user reaches the bottom',
    (tester) async {
      await startStream(tester);
      model.append(1);
      await wheel(tester, -12);
      final reading = position(tester).pixels;
      expect(position(tester).extentAfter, greaterThanOrEqualTo(12));
      for (var i = 0; i < 5; i++) {
        model.append(2);
        await tester.pump(const Duration(milliseconds: 32));
        expect(position(tester).pixels, reading);
      }
      await layout(tester);
      expect(position(tester).pixels, reading);

      await wheel(tester, 32);
      final halfway = position(tester).pixels;
      expect(position(tester).extentAfter, greaterThan(0));
      model.append(2);
      await layout(tester);
      expect(position(tester).pixels, halfway);

      await wheel(tester, 10000);
      expect(position(tester).extentAfter, 0);
      final bottom = position(tester).pixels;
      model.append(4);
      await layout(tester);
      expect(position(tester).pixels, greaterThan(bottom));
      expect(position(tester).extentAfter, 0);
    },
  );

  testWidgets(
    'dragging into history keeps control through replay and completion',
    (tester) async {
      await startStream(tester);
      final gesture = await tester.startGesture(tester.getCenter(list));
      await gesture.moveBy(const Offset(0, 35));
      await gesture.moveBy(const Offset(0, 70));
      await tester.pump();
      final reading = position(tester).pixels;
      expect(position(tester).extentAfter, greaterThan(48));
      model.append(3);
      await layout(tester);
      expect(position(tester).pixels, reading);
      await gesture.up();
      await layout(tester);
      final released = position(tester).pixels;
      model.append(2, replay: true);
      await layout(tester);
      model.emit('message.completed', {'message_id': 'a', 'role': 'assistant'});
      model.emit('run.completed', {'status': 'completed'});
      await layout(tester);
      expect(position(tester).pixels, released);
    },
  );

  testWidgets('a cached long conversation opens at the newest message', (
    tester,
  ) async {
    model.append(20, replay: true);
    await mount(tester);
    await layout(tester);
    expect(position(tester).pixels, greaterThan(200));
    expect(position(tester).extentAfter, 0);
  });
}
