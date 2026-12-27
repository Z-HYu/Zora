import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:i18n/i18n.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/agent_client/run_operation.dart';
import 'package:zora_flutter/features/runs/run_actions.dart';
import 'package:zora_flutter/features/runs/run_labels.dart';
import 'package:zora_flutter/features/runs/widgets/agui_stream_widgets.dart';
import 'package:zora_flutter/features/runs/widgets/run_trace_inspector.dart';
import 'package:zora_flutter/features/runs/widgets/timeline_builder.dart';
import 'package:zora_flutter/features/runs/widgets/trace_builder.dart';
import 'package:zora_flutter/theme.dart';

void main() {
  final english = AppLocalizationsEn();

  final state = const EventReducer().reduceTimeline(
    const RunTimelineState(),
    ZoraEvent(
      eventId: 'route',
      runId: 'r',
      seq: 1,
      createdAt: 1,
      source: 'system',
      scope: 'local',
      type: 'step.finished',
      isReplay: true,
      payload: const {
        'step_name': 'task_route',
        'source': 'model',
        'reason': 'image_direct',
        'classifier': 'matched',
        'complexity': 'simple',
        'thinking': 'on',
      },
    ),
  )!;

  testWidgets('switching language updates a narrow trace sidebar in place', (
    tester,
  ) async {
    final panel = RunTraceInspector(
      runId: 'r',
      timelineState: state,
      onClose: () {},
    );
    for (final strings in [english, defaultStrings, english]) {
      await tester.pumpWidget(
        ShadApp(
          locale: Locale(strings.localeName),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: ZoraTheme.lightTheme,
          home: Align(
            alignment: Alignment.topRight,
            child: SizedBox(width: 280, child: panel),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(strings.appTrace), findsOneWidget);
      expect(find.text(strings.runTraceRoute), findsOneWidget);
    }
  });

  testWidgets(
    'narrow reasoning and state cards localize without changing payloads',
    (tester) async {
      const content = Column(
        children: [
          AgUiReasoningStream(
            text: '用户文本',
            streaming: false,
            hasEncrypted: true,
            durationMs: 530,
          ),
          AgUiStateDeltaCard(
            delta: TimelineStateDelta(
              eventId: 'e1',
              rev: 4,
              createdAt: 1,
              entries: [StateDeltaEntry(key: 'file', current: '记录.txt')],
            ),
          ),
        ],
      );
      for (final strings in [english, defaultStrings]) {
        await tester.pumpWidget(
          ShadApp(
            locale: Locale(strings.localeName),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: ZoraTheme.lightTheme,
            home: const Align(child: SizedBox(width: 280, child: content)),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          find.text(strings.runReasonedTime(strings.runTimeMs('530'))),
          findsOneWidget,
        );
        expect(find.text(strings.runEncryptionVerified), findsOneWidget);
        expect(find.text(strings.runRevision(4)), findsOneWidget);
        expect(find.text(strings.runChangeCount(1)), findsOneWidget);
        expect(find.text('记录.txt'), findsOneWidget);
      }
    },
  );

  test('changing language reprojects retained timeline and trace labels', () {
    final timeline = TimelineProjector();
    final trace = RunTraceProjector();
    for (final strings in [defaultStrings, english, defaultStrings]) {
      final items = timeline.project(state, strings: strings);
      expect(
        items.whereType<TimelineStepPill>().single.summary,
        strings.runImageViaModel,
      );
      expect(timeline.project(state, strings: strings), same(items));
      final summary = trace.project(state, strings: strings);
      expect(summary.spans.single.name, strings.runTraceRoute);
      expect(
        summary.spans.single.detail,
        '${strings.runSimpleTask} · ${strings.runThinkingOn}',
      );
      expect(summary.spans.single.payload['complexity'], 'simple');
      expect(summary.spans.single.payload['thinking'], 'on');
      expect(trace.project(state, strings: strings), same(summary));
    }
  });

  test(
    'date, timing, privacy and step labels follow the selected language',
    () {
      expect(english.runCalendarDate(7, 4), '7/4');
      expect(defaultStrings.runCalendarDate(7, 4), '7月4日');
      expect(formatAgUiDuration(80, english), '80ms');
      expect(formatAgUiDuration(1201, defaultStrings), '1.2秒');
      expect(formatAgUiDuration(119900, defaultStrings), '2分0秒');
      expect(formatAgUiDuration(119900, english), '2m 0s');
      expect(defaultStrings.statusLabel('waiting_for_user_input'), '等待输入');
      expect(english.statusLabel('waiting_for_approval'), 'Awaiting approval');
      expect(defaultStrings.privacyLabel('allow_lan'), '允许局域网');
      expect(english.privacyLabel('local_only'), 'This device only');
      expect(defaultStrings.compactStrategy('rolling_summary'), '滚动摘要');
      expect(english.compactStrategy('custom'), 'custom');
      expect(defaultStrings.reasoningMode('high'), '思考模式：高');
      expect(english.runChangeCount(1), '1 change');
      expect(english.runChangeCount(2), '2 changes');
    },
  );

  test('command explanations follow the locale and preserve server text', () {
    const command = RunOperation(
      commandId: 'one',
      commandType: 'run.create',
      threadId: 't',
      message: 'run.dispatch_failed',
    );
    expect(
      command.localizedMessage(english),
      'Couldn’t send. Check your connection.',
    );
    expect(command.localizedMessage(defaultStrings), '未能发送，请检查连接。');
    final rejected = command.transition(
      OperationPhase.rejected,
      'Runtime detail',
    );
    expect(rejected.localizedMessage(english), 'Runtime detail');
    expect(english.runSteps(1), 'Execution · 1 step');
    expect(english.runSteps(2), 'Execution · 2 steps');
  });
}
