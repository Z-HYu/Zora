/// Run with:
/// flutter drive --profile -d macos --driver=test_driver/integration_test.dart
///   --target=integration_test/stream_profile_test.dart
library;

import 'dart:io';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/app/app_bootstrap.dart';
import 'package:zora_flutter/features/runs/run_providers.dart';
import 'package:zora_flutter/theme.dart';
import 'package:zora_flutter/ui/app_shell.dart';

import '../test/support/fake_agent_transport.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized()
    ..framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;

  testWidgets('measure foreground and background token delivery', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final fake = FakeAgentTransport();
    final app = AppBootstrap.initialize(
      prefs: await SharedPreferences.getInstance(),
      transport: fake,
      agentUrl: 'ws://test.invalid',
    );
    addTearDown(app.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: app.container,
        child: ShadApp(theme: ZoraTheme.lightTheme, home: const ZoraAppShell()),
      ),
    );
    final view = tester.view;
    final hz = view.display.refreshRate;
    final budget = 1000000 / (hz > 0 ? hz : 60);
    final results = <Map<String, Object>>[];
    for (var sample = 0; sample < 6; sample++) {
      final id = 'thread-$sample';
      final other = 'other-$sample';
      final projection = app.container.read(runProjectionProvider.notifier);
      projection.selectThread(id);
      void send(String target, int seq, String type) {
        fake.emit(
          ZoraEvent(
            type: type,
            eventId: '$target-$seq',
            seq: seq,
            threadId: target,
            runId: 'run-$target',
            runSeq: 1,
            source: 'agent',
            scope: 'local',
            createdAt: seq,
            payload: type == 'message.delta'
                ? {
                    'role': 'assistant',
                    'message_id': 'm-$target',
                    'delta': 'text ',
                  }
                : const {},
          ),
        );
      }

      send(id, 1, 'run.started');
      send(other, 1, 'run.started');
      fake.emit(
        ZoraEvent(
          eventId: 'history-$id',
          type: 'thread.messages_response',
          seq: 0,
          source: 'system',
          scope: 'local',
          createdAt: 1,
          payload: {
            'command_id': fake.messageCommandIds[id],
            'thread_id': id,
            'messages': [],
            'has_more': false,
          },
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final frames = <FrameTiming>[];
      void collect(List<FrameTiming> timings) => frames.addAll(timings);
      SchedulerBinding.instance.addTimingsCallback(collect);
      try {
        for (var seq = 2; seq < 102; seq++) {
          send(id, seq, 'message.delta');
          send(other, seq, 'message.delta');
          await tester.pump();
        }
        // Engine timing reports are batched in profile mode.
        await Future<void>.delayed(const Duration(milliseconds: 1200));
      } finally {
        SchedulerBinding.instance.removeTimingsCallback(collect);
      }
      final state = app.container.read(runProjectionProvider);
      for (final target in [id, other]) {
        expect(state.timelineFor(target).messages['m-$target'], 'text ' * 100);
        send(target, 102, 'run.completed');
      }
      expect(frames, isNotEmpty);
      int p95(Iterable<Duration> values) {
        final sorted = values.map((d) => d.inMicroseconds).toList()..sort();
        return sorted[(sorted.length * .95).ceil() - 1];
      }

      if (sample != 0) {
        final result = {
          'sample': sample,
          'width': view.physicalSize.width / view.devicePixelRatio,
          'height': view.physicalSize.height / view.devicePixelRatio,
          'refresh_hz': hz,
          'frames': frames.length,
          'ui_p95_us': p95(frames.map((f) => f.buildDuration)),
          'raster_p95_us': p95(frames.map((f) => f.rasterDuration)),
          'over_budget': frames
              .where(
                (f) =>
                    f.buildDuration.inMicroseconds > budget ||
                    f.rasterDuration.inMicroseconds > budget,
              )
              .length,
          'max_rss_bytes': ProcessInfo.maxRss,
        };
        results.add(result);
        debugPrint('Stream profile $result');
      }
    }
    binding.reportData = {'samples': results};
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
