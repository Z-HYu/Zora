import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/agent_client/run_operation.dart';
import 'package:zora_flutter/features/runs/run_actions.dart';
import 'package:zora_flutter/features/runs/widgets/run_trace_inspector.dart';
import 'package:zora_flutter/features/runs/widgets/timeline_builder.dart';
import 'package:zora_flutter/features/runs/widgets/trace_builder.dart';
import 'package:zora_flutter/l10n/app_localizations_en.dart';
import 'package:zora_flutter/l10n/l10n.dart';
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
      expect(find.text(strings.runTrace), findsOneWidget);
      expect(find.text(strings.runTraceRoute), findsOneWidget);
    }
  });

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
      expect(trace.project(state, strings: strings), same(summary));
    }
  });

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
