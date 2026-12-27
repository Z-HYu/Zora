import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/features/runs/run_repository.dart';
import 'package:zora_flutter/features/runs/widgets/run_timeline.dart';
import 'package:zora_flutter/theme.dart';

import '../../support/fake_agent_transport.dart';
import '../../support/test_run_actions.dart';

class _Repository extends RunRepository {
  _Repository(this.transport) : super(client: transport);

  final FakeAgentTransport transport;
  final sent = <List<Map<String, dynamic>>>[];
  Map<String, dynamic>? skill;
  String? sentPrivacyMode;
  int turnIndex = 0;
  int seq = 0;

  @override
  Future<bool> createRun(
    String prompt, {
    required String runId,
    required String threadId,
    String? commandId,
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
    transport.emit(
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
  late TestRunActions vm;
  final retry = find.byTooltip('重试');

  setUp(() {
    repo = _Repository(FakeAgentTransport()..connect());
    vm = TestRunActions(repository: repo, transport: repo.transport);
  });
  tearDown(() {
    vm.dispose();
    repo.transport.dispose();
  });

  void openThread({
    bool loaded = true,
    List<Map<String, Object>> rows = const [],
  }) {
    vm
      ..start()
      ..selectThread('t');
    if (!loaded) return;
    repo.transport.emit(
      ZoraEvent(
        eventId: 'history',
        type: 'thread.messages_response',
        seq: 0,
        createdAt: 1,
        source: 'system',
        scope: 'local',
        payload: {
          'command_id': repo.transport.messageCommandIds['t'],
          'thread_id': 't',
          'messages': rows,
          'has_more': false,
        },
      ),
    );
  }

  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(
      ShadApp(
        theme: ZoraTheme.lightTheme,
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: vm.wrap(const RunTimeline(filterThreadId: 't')),
          ),
        ),
      ),
    );
    // The pending approval indicator animates continuously.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  for (final fromHistory in [false, true]) {
    testWidgets('a stopped reply is marked once, history=$fromHistory', (
      tester,
    ) async {
      if (fromHistory) {
        openThread(
          rows: [
            {
              'id': 'a1',
              'thread_id': 't',
              'run_id': 'r1',
              'run_seq': 1,
              'role': 'assistant',
              'created_at': 4,
              'content_json': [
                {
                  'id': 'a1',
                  'role': 'assistant',
                  'content': 'unfinished reply',
                },
              ],
              'terminal': {
                'status': 'cancelled',
                'interrupted_message_id': 'a1',
              },
            },
          ],
        );
      } else {
        openThread();
        repo.turn('question');
        repo.emit('message.delta', {
          'message_id': 'a1',
          'role': 'assistant',
          'delta': 'unfinished reply',
        });
        repo.emit('run.cancelled', {
          'status': 'cancelled',
          'interrupted_message_id': 'a1',
        });
      }
      await mount(tester);
      expect(vm.timelineFor('t').messages['a1'], 'unfinished reply');
      expect(find.textContaining('回复已中断'), findsOneWidget);
      expect(find.textContaining('任务已取消'), findsNothing);
      expect(vm.canSend, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      vm.dispose();
    });
  }

  testWidgets('a failed history page waits for a click, even on remount', (
    tester,
  ) async {
    openThread(loaded: false);
    repo.transport.emit(
      ZoraEvent(
        eventId: 'error',
        type: 'error',
        seq: 0,
        createdAt: 1,
        source: 'system',
        scope: 'local',
        payload: {
          'command_id': repo.transport.messageCommandIds['t'],
          'command_type': 'thread.messages',
          'thread_id': 't',
        },
      ),
    );
    repo.transport.commands.clear();
    await mount(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    await mount(tester);
    await tester.pump(const Duration(seconds: 10));
    expect(repo.transport.commands, isEmpty);
    final sync = find.text('重试同步');
    await tester.tap(sync);
    await tester.tap(sync);
    expect(repo.transport.commands, ['messages:t:null']);
    expect(repo.sent, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    vm.dispose();
  });

  testWidgets('retry uses its own user message and resists rapid double taps', (
    tester,
  ) async {
    openThread();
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
    await tester.pumpWidget(const SizedBox.shrink());
    vm.dispose();
  });

  testWidgets(
    'failed direct image turn retains intent and ordered attachments',
    (tester) async {
      openThread();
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
      repo.emit('run.failed', {'error': 'failed', 'retry_count': 2});
      await mount(tester);
      await tester.pump(const Duration(seconds: 10));
      expect(find.textContaining('自动重试'), findsNothing);
      expect(repo.sent, isEmpty);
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
      await tester.pumpWidget(const SizedBox.shrink());
      vm.dispose();
    },
  );

  for (final fromHistory in [false, true]) {
    testWidgets(
      'retry reclassifies a model-selected render, history=$fromHistory',
      (tester) async {
        const prompt = '帮我生成一张海报';
        if (fromHistory) {
          openThread(
            rows: [
              {
                'id': 'm1',
                'thread_id': 't',
                'run_id': 'r1',
                'run_seq': 1,
                'role': 'user',
                'created_at': 1,
                'content_json': [
                  {
                    'id': 'm1',
                    'role': 'user',
                    'content': prompt,
                    'metadata': {'model_image': true},
                  },
                ],
                'terminal': {'status': 'failed'},
              },
            ],
          );
        } else {
          openThread();
          repo.turn(prompt);
          repo.emit('step.finished', {
            'step_name': 'task_route',
            'reason': 'image_direct',
            'source': 'model',
            'classifier': 'matched',
          });
          repo.emit('run.failed', {'error': 'failed'});
        }
        await mount(tester);
        await tester.tap(retry);
        expect(repo.sent.single.single, {'type': 'text', 'text': prompt});
        await tester.pumpWidget(const SizedBox.shrink());
        vm.dispose();
      },
    );
  }

  testWidgets('cancelled task retries its chosen skill but no tool decision', (
    tester,
  ) async {
    openThread();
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
    await tester.pumpWidget(const SizedBox.shrink());
    vm.dispose();
  });

  testWidgets('retry waits for pending approvals to resolve', (tester) async {
    openThread();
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
      openThread();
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
