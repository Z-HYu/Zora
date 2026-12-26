import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/runs/thread_timeline.dart';
import 'package:zora_flutter/features/runs/widgets/timeline_builder.dart';
import 'package:zora_flutter/features/runs/widgets/tool_surface.dart';

class _LocalNetwork extends HttpOverrides {}

Future<List<TimelineGenUiCard>> _run() async {
  final home = await Directory.systemTemp.createTemp('zora-agui-');
  final workspace = await Directory('${home.path}/workspace').create();
  await File('${workspace.path}/package.json')
      .writeAsString('{"name":"e2e-sentinel"}');
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  final process = await Process.start(
    'bun',
    ['run', 'src/index.ts'],
    workingDirectory: Directory('../../core/zora_agent').absolute.path,
    environment: {
      'HOME': home.path,
      'ZORA_HOME': '${home.path}/.zora',
      'ZORA_USER': 'default',
      'ZORA_WORKSPACE': workspace.path,
      'ZORA_AGENT_PORT': '$port',
    },
  );
  final output = StringBuffer();
  process.stdout.transform(utf8.decoder).listen(output.write);
  process.stderr.transform(utf8.decoder).listen(output.write);
  final url = 'ws://127.0.0.1:$port';
  final threadId = const Uuid().v4();
  final runId = const Uuid().v4();
  final events = <ZoraEvent>[];
  final client = AgentClient();
  client.events.listen(events.add);
  Future<ZoraEvent> waitFor(String type) => client.events
      .firstWhere((e) => e.type == type)
      .timeout(
        const Duration(seconds: 10),
        onTimeout: () => throw StateError(
          'Missing $type. Received ${events.map((e) => e.type)}. $output',
        ),
      );
  Future<void> connect() async {
    final ready = waitFor('system.capabilities');
    client.connect(url: url);
    await ready;
  }

  try {
    for (var attempt = 0; attempt < 100; attempt++) {
      try {
        final probe = await Socket.connect('127.0.0.1', port);
        await probe.close();
        break;
      } on SocketException {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
    await connect();
    final done = waitFor('run.completed');
    expect(
      await client.createRun(
        'read package.json',
        threadId: threadId,
        runId: runId,
        modelId: 'mock-backend',
        privacyMode: 'local_only',
      ),
      isTrue,
    );
    await done;
    final live = ThreadTimeline(const EventReducer());
    final cards = <TimelineGenUiCard>[];
    final run = events.where((e) => e.runId == runId && e.seq > 0).toList();
    expect(run.map((e) => e.seq), List.generate(run.length, (i) => i + 1));
    for (final event in run) {
      live.accept(event).toList();
      if (event.type == 'activity.snapshot' || event.type == 'activity.delta') {
        final active = buildTimelineItems(live.run(runId)!)
            .whereType<TimelineGenUiCard>();
        expect(active, hasLength(1), reason: event.type);
        cards.add(active.single);
      }
    }
    expect(cards, hasLength(2));
    expect(
      run.where((e) => e.type == 'tool.completed'),
      hasLength(1),
      reason: run
          .where((e) => e.type.startsWith('tool.'))
          .map((e) => [e.type, e.payload])
          .toString(),
    );
    expect(
      run
          .singleWhere((e) => e.type == 'tool.completed')
          .payload['result']
          .toString(),
      contains('e2e-sentinel'),
    );
    await connect();
    final page = waitFor('thread.messages_response');
    client.fetchThreadMessages(threadId);
    final payload = (await page).payload as Map;
    final restored = ThreadTimeline(const EventReducer())
      ..addPage(threadId, payload);
    final state = restored.stateFor(
      activeRunId: null,
      latestRunId: runId,
      status: 'completed',
    );
    cards.add(buildTimelineItems(state).whereType<TimelineGenUiCard>().single);
    expect(cards.last.props, cards[1].props);
    expect(state.messages, live.run(runId)!.messages);
    expect(state.reasoning, live.run(runId)!.reasoning);
    expect(state.toolArgs, live.run(runId)!.toolArgs);
    expect(
      buildTimelineItems(state)
          .whereType<TimelineMetaCompleted>()
          .single
          .durationMs,
      isNotNull,
    );
    final replay = waitFor('events.replay_response');
    client.replayRun(runId, commandId: const Uuid().v4(), fromSeq: 1);
    expect((await replay).payload['ok'], true);
    expect(
      events.where((e) => e.isReplay).map((e) => e.eventId),
      run.map((e) => e.eventId),
    );
    return cards;
  } catch (error, stack) {
    throw StateError('$error\n$stack\n${events.map((e) => e.type)}');
  } finally {
    client.dispose();
    process.kill();
    await process.exitCode;
    await home.delete(recursive: true);
  }
}

void main() {
  testWidgets(
    'real Runtime, Flutter socket, AG-UI replay and A2UI renderer agree',
    (tester) async {
      final cards = await tester.runAsync(
        () => HttpOverrides.runWithHttpOverrides(_run, _LocalNetwork()),
      );
      expect(cards, isNotNull);
      for (final (i, card) in cards!.indexed) {
        expect(card.validationFailed, isFalse);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ToolSurface(
                key: ValueKey(i == 2 ? 'reconnected' : 'live'),
                content: card.props,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('file.read'), findsOneWidget);
        expect(find.text(i == 0 ? '正在执行' : '已完成'), findsOneWidget);
      }
    },
  );
}
