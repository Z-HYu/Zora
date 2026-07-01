import 'package:flutter/material.dart';
import 'package:flutter_smooth_markdown/flutter_smooth_markdown.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/theme.dart';
import 'package:zora_flutter/ui/widgets/run_timeline.dart';

void main() {
  testWidgets('RunTimeline stream rendering test with SmoothMarkdown', (WidgetTester tester) async {
    // Build our widget tree with ShadApp and RunTimeline
    await tester.pumpWidget(
      ShadApp(
        theme: ZoraTheme.lightTheme,
        darkTheme: ZoraTheme.darkTheme,
        themeMode: ThemeMode.dark,
        home: const Scaffold(
          body: RunTimeline(filterRunId: 'test_run'),
        ),
      ),
    );

    // Initial state: should show "Initializing agent stream..."
    expect(find.text('Initializing agent stream...'), findsOneWidget);

    final now = DateTime.now().millisecondsSinceEpoch;

    // 1. Simulate run.started event
    AgentClient().eventController.add(
      ZoraEvent(
        eventId: 'evt_1',
        type: 'run.started',
        runId: 'test_run',
        seq: 1,
        createdAt: now,
        source: 'agent',
        scope: 'run',
        payload: {},
      ),
    );
    await tester.pump();

    // Verify run started log renders
    expect(find.textContaining('Run started'), findsOneWidget);

    // 2. Simulate message.delta event with text "Hello"
    AgentClient().eventController.add(
      ZoraEvent(
        eventId: 'evt_2',
        type: 'message.delta',
        runId: 'test_run',
        seq: 2,
        createdAt: now + 100,
        source: 'agent',
        scope: 'run',
        payload: {
          'message_id': 'msg_1',
          'delta': 'Hello',
          'role': 'assistant',
        },
      ),
    );
    await tester.pump();

    // Verify SmoothMarkdown renders the accumulated output
    expect(find.byType(SmoothMarkdown), findsOneWidget);
    expect(find.textContaining('Hello'), findsOneWidget);

    // 3. Simulate message.delta event with further text " **world**"
    AgentClient().eventController.add(
      ZoraEvent(
        eventId: 'evt_3',
        type: 'message.delta',
        runId: 'test_run',
        seq: 3,
        createdAt: now + 200,
        source: 'agent',
        scope: 'run',
        payload: {
          'message_id': 'msg_1',
          'delta': ' **world**',
          'role': 'assistant',
        },
      ),
    );
    await tester.pump();

    // The text should be accumulated to "Hello **world**"
    expect(find.byType(SmoothMarkdown), findsOneWidget);
    // When rendered as markdown, the SmoothMarkdown should render bold world or plain text match
    expect(find.textContaining('world'), findsOneWidget);
  });
}

