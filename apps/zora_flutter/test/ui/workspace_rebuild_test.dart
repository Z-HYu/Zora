import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/features/approvals/widgets/approvals_panel.dart';
import 'package:zora_flutter/features/runs/run_providers.dart';
import 'package:zora_flutter/features/runs/widgets/run_composer.dart';
import 'package:zora_flutter/features/runs/widgets/run_detail_pane.dart';
import 'package:zora_flutter/features/runs/widgets/run_timeline.dart';
import 'package:zora_flutter/features/runs/widgets/thread_list_sidebar.dart';
import 'package:zora_flutter/theme.dart';
import 'package:zora_flutter/ui/app_shell.dart';
import 'package:zora_flutter/ui/components/buttons.dart';
import 'package:zora_flutter/ui/components/select.dart';
import 'package:zora_flutter/ui/widgets/compact_nav_bar.dart';
import 'package:zora_flutter/ui/widgets/top_header.dart';

import '../support/fake_agent_transport.dart';

void main() {
  for (final compact in [false, true]) {
    final layout = compact ? 'compact' : 'desktop';
    testWidgets('$layout isolates streams, approval counts and rows', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(compact ? 390 : 1280, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final fake = FakeAgentTransport();
      addTearDown(fake.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            agentTransportProvider.overrideWithValue(fake),
            sharedPreferencesProvider.overrideWithValue(
              await SharedPreferences.getInstance(),
            ),
          ],
          child: ShadApp(
            theme: ZoraTheme.lightTheme,
            home: const ZoraAppShell(),
          ),
        ),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ZoraAppShell)),
        listen: false,
      );
      void emit(
        String type,
        Map<String, Object?> payload, {
        String? thread,
        int seq = 0,
      }) {
        fake.emit(
          ZoraEvent(
            eventId: '$thread-$seq',
            type: type,
            seq: seq,
            runId: thread == null ? null : 'run-$thread',
            threadId: thread,
            runSeq: thread == null ? null : 1,
            createdAt: seq,
            source: 'agent',
            scope: 'local',
            payload: payload,
          ),
        );
      }

      void delta(String id, int seq) => emit(
        'message.delta',
        {'message_id': 'm', 'role': 'assistant', 'delta': 'text'},
        thread: id,
        seq: seq,
      );
      void approval(String id) => emit('approval.list_response', {
        'approvals': [
          {
            'id': id,
            'summary': 'Review $id',
            'thread_id': 'b',
            'run_id': 'run-b',
            'tool_call_id': 'call-$id',
          },
        ],
      });
      fake.connect();
      emit('model.list_response', {
        'models': [
          {'id': 'chat', 'name': 'Chat', 'isActive': true},
        ],
      });
      emit('run.started', {}, thread: 'a', seq: 1);
      emit('thread.messages_response', {
        'thread_id': 'a',
        'command_id': fake.messageCommandIds['a'],
        'messages': [],
        'has_more': false,
      });
      emit('run.started', {}, thread: 'b', seq: 1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(RunDetailPane), findsOneWidget);
      expect(find.byType(RunTimeline), findsOneWidget);
      expect(find.byType(ZoraSelect<String>), findsOneWidget);
      var backgroundChanges = 0;
      final background = container.listen(
        threadTimelineProvider((
          scope: container.read(runProjectionProvider).scope,
          threadId: 'b',
        )),
        (_, _) => backgroundChanges++,
      );
      addTearDown(background.close);
      final timeline = tester.element(find.byType(RunTimeline));
      final header = tester.element(
        find
            .descendant(
              of: find.byType(RunDetailPane),
              matching: find.byType(Consumer),
            )
            .first,
      );
      var timelineBuilds = 0;
      var headerBuilds = 0;
      final builds = <Type>{};
      final original = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (element, builtOnce) {
        builds.add(element.widget.runtimeType);
        if (identical(element, timeline)) timelineBuilds++;
        if (identical(element, header)) headerBuilds++;
        original?.call(element, builtOnce);
      };
      addTearDown(() => debugOnRebuildDirtyWidget = original);
      final chrome = compact ? CompactNavBar : TopHeader;
      for (var seq = 2; seq < 102; seq++) {
        delta('b', seq);
        await tester.pump();
      }
      await tester.pump();
      await tester.pump();
      expect(
        container.read(runProjectionProvider).timelineFor('b').messages['m'],
        'text' * 100,
      );
      for (final type in [
        ZoraAppShell,
        chrome,
        ThreadListSidebar,
        RunComposer,
        RunDetailPane,
        RunTimeline,
      ]) {
        expect(
          builds,
          isNot(contains(type)),
          reason: '$type rebuilt for background text',
        );
      }
      expect(headerBuilds, 0);
      expect(timelineBuilds, 0);
      expect(builds, isNot(contains(ZoraSelect<String>)));
      expect(backgroundChanges, greaterThan(0));
      backgroundChanges = 0;
      builds.clear();
      for (var seq = 2; seq < 102; seq++) {
        delta('a', seq);
        await tester.pump();
      }
      expect(
        container.read(runProjectionProvider).timelineFor('a').messages['m'],
        'text' * 100,
      );
      await tester.pump();
      expect(timelineBuilds, greaterThan(0));
      expect(headerBuilds, 0);
      expect(builds, isNot(contains(chrome)));
      expect(builds, isNot(contains(ThreadListSidebar)));
      expect(builds, isNot(contains(RunComposer)));
      expect(builds, isNot(contains(ZoraSelect<String>)));
      expect(backgroundChanges, 0);
      approval('one');
      await tester.pump();
      await tester.pump();
      expect(builds, contains(chrome));
      if (compact) {
        await tester.tap(find.text('审批'));
      } else {
        await tester.tap(find.text('1 个审批挂起'));
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Review one'), findsOneWidget);
      builds.clear();
      approval('two');
      await tester.pump();
      await tester.pump();
      expect(find.text('Review two'), findsOneWidget);
      expect(builds, contains(ApprovalsPanel));
      expect(builds, isNot(contains(chrome)));
      debugOnRebuildDirtyWidget = original;
      final allow = find.widgetWithText(ZoraButton, '批准');
      await tester.tap(allow);
      await tester.pump();
      expect(tester.widget<ZoraButton>(allow).onPressed, isNull);
      expect(
        tester
            .widget<ZoraButton>(find.widgetWithText(ZoraButton, '拒绝'))
            .onPressed,
        isNull,
      );
      expect(fake.commands.where((c) => c.startsWith('approval:')), [
        'approval:run-b:call-two:two:approved',
      ]);
      emit('error', {
        'command_type': 'approval.resolve',
        'command_id': fake.commandIds['approval.resolve'],
        'approval_id': 'two',
        'message': 'Approval was rejected',
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(tester.widget<ZoraButton>(allow).onPressed, isNotNull);
      expect(find.text('Approval was rejected'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 500));
    });
  }
}
