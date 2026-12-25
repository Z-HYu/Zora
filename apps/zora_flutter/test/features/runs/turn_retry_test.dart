import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/runs/run_repository.dart';
import 'package:zora_flutter/features/runs/run_view_model.dart';
import 'package:zora_flutter/features/runs/widgets/run_timeline.dart';
import 'package:zora_flutter/theme.dart';

class _Repository extends RunRepository {
  _Repository() : super(client: AgentClient());

  final stream = StreamController<ZoraEvent>.broadcast(sync: true);
  final sent = <List<Map<String, dynamic>>>[];
  Map<String, dynamic>? skill;
  String? sentPrivacyMode;
  int turnIndex = 0;
  int seq = 0;

  @override
  Stream<ZoraEvent> get events => stream.stream;
  @override
  Stream<bool> get connectionStatus => const Stream.empty();
  @override
  bool get isConnected => false;

  @override
  Future<bool> createRun(
    String prompt, {
    required String runId,
    required String threadId,
    List<Map<String, dynamic>>? input,
    String? modelId,
    Map<String, dynamic>? skillSelection,
    String privacyMode = 'allow_cloud',
  }) async {
    expect(runId, isNot('r'));
    expect(threadId, 't');
    expect(input!.first['text'], prompt);
    skill = skillSelection;
    sentPrivacyMode = privacyMode;
    sent.add(input);
    return true;
  }

  void emit(String type, [Map<String, dynamic> payload = const {}]) {
    if (type == 'run.started') {
      turnIndex++;
      seq = 0;
    }
    seq++;
    stream.add(
      ZoraEvent(
        eventId: 'e${turnIndex}_$seq',
        runId: 'r$turnIndex',
        runSeq: turnIndex,
        threadId: 't',
        type: type,
        seq: seq,
        createdAt: seq,
        source: 'agent',
        scope: 'local',
        isReplay: false,
        payload: payload,
      ),
    );
  }

  void turn(String prompt, {Map<String, dynamic> metadata = const {}}) {
    emit('run.started');
    final message = {'message_id': 'm$turnIndex', 'role': 'user'};
    emit('message.started', {...message, ...metadata});
    emit('message.delta', {...message, 'delta': prompt});
    emit('message.completed', message);
  }
}

void main() {
  late _Repository repo;
  late RunViewModel vm;
  final retry = find.byTooltip('重试');

  setUp(() {
    repo = _Repository();
    vm = RunViewModel(repository: repo);
  });
  tearDown(() async {
    vm.dispose();
    await repo.stream.close();
  });

  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(
      ShadApp(
        theme: ZoraTheme.lightTheme,
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: RunTimeline(viewModel: vm, filterThreadId: 't'),
          ),
        ),
      ),
    );
    // The pending approval indicator animates continuously.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('retry uses its own user message and resists rapid double taps', (
    tester,
  ) async {
    vm.start();
    repo.turn('first\n  question');
    repo.emit('message.delta', {
      'message_id': 'a',
      'role': 'assistant',
      'delta': 'reply',
    });
    repo.emit('run.completed');
    repo.turn('second');
    repo.emit('run.cancelled');
    await mount(tester);
    expect(retry, findsNWidgets(2));
    expect(find.byIcon(LucideIcons.refreshCcw), findsNWidgets(2));
    await tester.tap(retry.first);
    await tester.tap(retry.first);
    expect(repo.sent, [
      [
        {'type': 'text', 'text': 'first\n  question'},
      ],
    ]);
    expect(vm.timelineFor('t').isTerminal, isFalse);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(retry, findsNothing);
    expect(find.text('second'), findsOneWidget);
  });

  testWidgets(
    'failed direct image turn retains intent and ordered attachments',
    (tester) async {
      vm.start();
      repo.turn(
        'sky',
        metadata: {
          'attachments': [
            for (final name in ['b.png', 'a.png'])
              {
                'kind': 'image',
                'path': '/tmp/$name',
                'name': name,
                'size': 72,
                'mime': 'image/png',
              },
          ],
        },
      );
      repo.emit('step.finished', {
        'step_name': 'task_route',
        'reason': 'image_direct',
      });
      repo.emit('run.failed', {'error': 'failed'});
      await mount(tester);
      await tester.tap(retry);
      expect(repo.sent.single, [
        {'type': 'text', 'text': 'sky', 'intent': 'image.generate'},
        for (final name in ['b.png', 'a.png'])
          {
            'type': 'image',
            'path': '/tmp/$name',
            'name': name,
            'size': 72,
            'mime': 'image/png',
          },
      ]);
    },
  );

  testWidgets('cancelled task retries its chosen skill but no tool decision', (
    tester,
  ) async {
    vm.start();
    const choice = {'mode': 'explicit', 'id': 'file-organizer'};
    repo.turn(
      'organize',
      metadata: {'skill_selection': choice, 'privacy_mode': 'local_only'},
    );
    repo.emit('run.cancelled');
    await mount(tester);
    await tester.tap(retry);
    expect(repo.skill, choice);
    expect(repo.sentPrivacyMode, 'local_only');
    expect(repo.sent.single.single, {'type': 'text', 'text': 'organize'});
  });

  testWidgets('retry waits for pending approvals to resolve', (tester) async {
    vm.start();
    repo.turn('question');
    repo.emit('approval.requested', {'approval_id': 'p'});
    repo.emit('run.completed');
    await mount(tester);
    expect(retry, findsNothing);
    repo.emit('approval.resolved', {'approval_id': 'p'});
    await tester.pumpAndSettle();
    expect(retry, findsOneWidget);
  });

  testWidgets(
    'partial history and remote messages cannot retry a previous request',
    (tester) async {
      vm.start();
      repo.turn('remote', metadata: {'remote': true});
      repo.emit('run.completed');
      repo.turn(
        'missing file',
        metadata: {
          'attachments': [
            {'name': 'a.png', 'kind': 'image'},
          ],
        },
      );
      repo.emit('run.completed');
      repo.emit('run.started');
      repo.emit('run.failed', {'error': 'missing event'});
      await mount(tester);
      expect(retry, findsNothing);
    },
  );
}
