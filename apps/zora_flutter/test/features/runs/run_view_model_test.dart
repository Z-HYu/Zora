import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/agent_transport.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/features/runs/run_repository.dart';
import 'package:zora_flutter/features/runs/run_view_model.dart';
import 'package:zora_flutter/features/runs/widgets/timeline_builder.dart';
import 'package:zora_flutter/features/runs/widgets/trace_builder.dart';

import '../../support/fake_agent_transport.dart';
import '../../support/test_run_view_model.dart';

void main() {
  late FakeAgentTransport transport;
  late RunViewModel vm;

  setUp(() {
    transport = FakeAgentTransport();
    vm = TestRunViewModel(repository: RunRepository(client: transport))
      ..start();
    transport.connect();
  });
  tearDown(() {
    vm.dispose();
    transport.dispose();
  });

  void emit(
    String type, {
    Map<String, dynamic> payload = const {},
    String? id,
    String? thread,
    String? run,
    int runSeq = 1,
    int seq = 0,
    int? createdAt,
    bool replay = false,
    String? commandId,
  }) {
    transport.emit(
      ZoraEvent(
        eventId: id ?? '$run-$seq',
        type: type,
        threadId: thread,
        runId: run,
        runSeq: run == null || seq == 0 ? null : runSeq,
        seq: seq,
        createdAt: createdAt ?? seq,
        source: 'system',
        scope: 'local',
        payload: {
          if (type == 'thread.messages_response') 'has_more': false,
          if (type == 'thread.messages_response' ||
              payload['command_type'] == 'thread.messages')
            'command_id': transport.messageCommandIds[payload['thread_id']],
          ...payload,
        },
        isReplay: replay,
        commandId: commandId,
      ),
    );
  }

  Map<String, dynamic> messageRow(
    String id,
    String run,
    int runSeq,
    String text, {
    String role = 'assistant',
    int createdAt = 1,
  }) => {
    'id': id,
    'thread_id': 't',
    'run_id': run,
    'run_seq': runSeq,
    'role': role,
    'content_json': [
      {'id': id, 'role': role, 'content': text},
    ],
    'created_at': createdAt,
  };

  test('a disconnected or deleted request cannot restore a stale page', () {
    vm.selectThread('t');
    final old = transport.lastMessagesCommandId;
    transport.transition(ConnectionPhase.disconnected);
    transport.connect();
    emit(
      'thread.list_response',
      payload: {
        'command_id': transport.lastThreadsCommandId,
        'threads': [
          {'id': 't'},
        ],
      },
    );
    vm.retrySync('t');
    expect(transport.lastMessagesCommandId, isNot(old));
    emit(
      'thread.messages_response',
      payload: {
        'thread_id': 't',
        'command_id': old,
        'messages': [messageRow('bad', 'r', 1, 'late')],
      },
    );
    expect(vm.timelineFor('t').events, isEmpty);
    expect(vm.canSend, isFalse);
    emit(
      'thread.messages_response',
      payload: {'thread_id': 't', 'messages': []},
    );
    expect(vm.canSend, isTrue);
    emit('thread.deleted', payload: {'thread_id': 't'});
    emit('run.started', thread: 't', run: 'r', seq: 1);
    emit(
      'thread.list_response',
      payload: {
        'threads': [
          {'id': 't'},
        ],
      },
    );
    expect(vm.selectedThreadId, isNull);
    expect(vm.timelineFor('t').events, isEmpty);
    expect(vm.threads, isEmpty);
  });

  test('an incomplete final page cannot unlock a thread', () {
    emit(
      'thread.list_response',
      payload: {
        'threads': [
          {'id': 't', 'active_run_id': 'r'},
        ],
      },
    );
    vm.selectThread('t');
    final command = transport.lastReplayCommandId;
    emit(
      'thread.messages_response',
      payload: {'thread_id': 't', 'messages': []},
    );
    emit(
      'thread.list_response',
      payload: {
        'threads': [
          {'id': 't', 'latest_run_id': 'r', 'status': 'completed'},
        ],
      },
    );
    emit(
      'events.replay_response',
      payload: {
        'run_id': 'r',
        'command_id': command,
        'ok': true,
        'from_seq': 1,
        'through_seq': 2,
        'high_watermark': 2,
        'last_returned_seq': 2,
        'returned_count': 2,
        'next_from_seq': 3,
        'has_more': false,
      },
    );
    expect(vm.canSend, isFalse);
    expect(vm.canRetrySync('t'), isTrue);
    vm.retrySync('t');
    expect(transport.commands.last, 'replay:r:1:null');
    emit(
      'run.started',
      thread: 't',
      run: 'r',
      seq: 1,
      replay: true,
      commandId: command,
    );
    expect(vm.timelineFor('t').events, isEmpty);
  });

  test(
    'switching endpoint drops selection, pending turns and old timelines',
    () {
      vm.createRun('private');
      final old = vm.selectedThreadId!;
      transport.connect(url: 'ws://different');
      expect(vm.selectedThreadId, isNull);
      expect(vm.threads, isEmpty);
      expect(vm.timelineFor(old).events, isEmpty);
      expect(transport.commands.where((c) => c.startsWith('replay:')), isEmpty);
    },
  );

  test('one active run per thread, new UUID and new sequence for each send', () {
    final uuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    vm.createRun('hello');
    final thread = vm.selectedThreadId!;
    final first = vm.activeRunId!;
    expect(thread, matches(uuid));
    expect(first, matches(uuid));
    expect(first, isNot(thread));
    expect(transport.lastCreate?['threadId'], thread);
    expect(transport.lastCreate?['runId'], first);
    vm.createRun('blocked');
    expect(transport.commands, isNot(contains('create:blocked')));
    emit('run.started', thread: thread, run: first, seq: 1);
    emit(
      'message.started',
      thread: thread,
      run: first,
      seq: 2,
      payload: {'message_id': 'user', 'role': 'user'},
    );
    emit(
      'message.delta',
      thread: thread,
      run: first,
      seq: 3,
      payload: {'message_id': 'user', 'role': 'user', 'delta': 'hello'},
    );
    emit(
      'message.completed',
      thread: thread,
      run: first,
      seq: 4,
      payload: {'message_id': 'user', 'role': 'user'},
    );
    emit('run.completed', thread: thread, run: first, seq: 5);
    expect(vm.activeRunId, isNull);
    expect(vm.timelineFor(thread).messages, {'user': 'hello'});
    vm.createRun('again');
    final next = vm.activeRunId!;
    expect(next, matches(uuid));
    expect(next, isNot(first));
    expect(transport.lastCreate?['threadId'], thread);
    expect(transport.lastCreate?['runId'], next);
    emit('run.started', thread: thread, run: next, runSeq: 2, seq: 1);
    expect(
      vm
          .timelineFor(thread)
          .events
          .where((e) => e.seq == 1)
          .map((e) => e.runId),
      [first, next],
    );
    expect(vm.timelineFor(thread).messages.values, ['hello']);
    expect(vm.timelineFor(thread).pendingTurn?.turn?.text, 'again');
    vm.cancelRun(next);
    expect(transport.commands.last, 'cancel:$next');
    expect(vm.activeRunId, next);
    emit('run.cancelled', thread: thread, run: next, runSeq: 2, seq: 2);
    expect(vm.activeRunId, isNull);
    expect(vm.threads.single['id'], thread);
  });

  test('blocked create and unrelated errors do not strand the active slot', () {
    vm.createRun('attempt');
    final thread = vm.selectedThreadId!;
    final run = vm.activeRunId!;
    emit(
      'error',
      thread: thread,
      run: run,
      payload: {'command_type': 'run.cancel'},
    );
    expect(vm.activeRunId, run);
    emit(
      'error',
      thread: thread,
      run: run,
      payload: {'command_type': 'run.create', 'message': 'rejected'},
    );
    expect(vm.activeRunId, isNull);
    expect(vm.timelineFor(thread).pendingTurn?.message, 'rejected');
    vm.createRun('retry');
    expect(vm.activeRunId, isNot(run));
  });

  test('thread history loads ascending pages and preserves a live turn', () {
    emit(
      'thread.list_response',
      payload: {
        'threads': [
          {'id': 't', 'title': 'chat'},
        ],
      },
    );
    vm.selectThread('t');
    vm.selectThread(null);
    vm.selectThread('t');
    expect(transport.commands.where((c) => c.startsWith('messages:')), [
      'messages:t:null',
    ]);
    emit('run.started', thread: 't', run: 'current', runSeq: 2, seq: 1);
    emit(
      'message.delta',
      thread: 't',
      run: 'current',
      runSeq: 2,
      seq: 2,
      payload: {'message_id': 'm3', 'role': 'user', 'delta': 'new'},
    );
    emit(
      'thread.messages_response',
      payload: {
        'thread_id': 't',
        'messages': [
          messageRow('m2', 'prior', 1, 'reply'),
          messageRow('m3', 'current', 2, 'new', role: 'user'),
        ],
        'has_more': true,
        'next_before_id': 'm2',
      },
    );
    expect(vm.timelineFor('t').messages.values, ['reply', 'new']);
    vm.loadOlderMessages('t');
    expect(transport.commands.last, 'messages:t:m2');
    emit(
      'thread.messages_response',
      payload: {
        'thread_id': 't',
        'messages': [messageRow('m1', 'prior', 1, 'original', role: 'user')],
        'has_more': false,
      },
    );
    expect(vm.hasOlderMessages('t'), isFalse);
    final state = vm.timelineFor('t');
    expect(state.messages.values, ['original', 'reply', 'new']);
    expect(
      buildTimelineItems(state)
          .whereType<TimelineUserMessage>()
          .map((item) => item.text),
      ['original', 'new'],
    );
    expect(vm.activeRunId, 'current');
    transport.commands.clear();
    transport.transition(ConnectionPhase.disconnected);
    expect(transport.commands, isEmpty);
    transport.connect();
    expect(transport.commands, [
      'threads',
      'approvals',
      'models',
      'replay:current:3:null',
    ]);
    final resume = transport.lastReplayCommandId;
    emit(
      'thread.list_response',
      payload: {
        'command_id': transport.lastThreadsCommandId,
        'threads': [
          {
            'id': 't',
            'latest_run_id': 'current',
            'active_run_id': null,
            'status': 'completed',
          },
        ],
      },
    );
    expect(vm.canSend, isFalse);
    emit(
      'message.delta',
      thread: 't',
      run: 'current',
      runSeq: 2,
      seq: 3,
      replay: true,
      commandId: resume,
      payload: {
        'message_id': 'm4',
        'role': 'assistant',
        'delta': 'completed offline',
      },
    );
    emit(
      'run.completed',
      thread: 't',
      run: 'current',
      runSeq: 2,
      seq: 4,
      replay: true,
      commandId: resume,
    );
    emit(
      'events.replay_response',
      payload: {
        'command_id': resume,
        'run_id': 'current',
        'from_seq': 3,
        'through_seq': 4,
        'high_watermark': 4,
        'last_returned_seq': 4,
        'next_from_seq': 5,
        'returned_count': 2,
        'ok': true,
        'has_more': false,
      },
    );
    expect(vm.activeRunId, isNull);
    expect(vm.canSend, isFalse);
    emit(
      'thread.messages_response',
      payload: {
        'thread_id': 't',
        'messages': [
          messageRow('m1', 'prior', 1, 'original', role: 'user'),
          messageRow('m2', 'prior', 1, 'reply'),
          messageRow('m3', 'current', 2, 'new', role: 'user'),
          messageRow('m4', 'current', 2, 'completed offline'),
        ],
      },
    );
    expect(vm.canSend, isTrue);
    expect(vm.timelineFor('t').isTerminal, isTrue);
    expect(vm.hasOlderMessages('t'), isFalse);
    expect(vm.timelineFor('t').messages.values, [
      'original',
      'reply',
      'new',
      'completed offline',
    ]);
    vm.loadRunRecords();
    expect(transport.commands.last, 'runs:t');
    emit(
      'run.list_response',
      payload: {
        'thread_id': 't',
        'runs': [
          {'id': 'current'},
        ],
      },
    );
    expect(vm.threads.single['id'], 't');
    expect(vm.debugSnapshot()['selected_thread']['runs'], [
      {'id': 'current'},
    ]);
  });

  for (final (cached, latest) in [(1, 50), (25, 49)]) {
    test(
      'reconnect replaces cached and live rows from $cached to $latest turns',
      () {
        final start = latest - 24;
        List<Map<String, dynamic>> turns(int start, int end) => [
          for (var i = start; i <= end; i++) ...[
            messageRow('u$i', 'r$i', i, 'question $i', role: 'user'),
            messageRow('a$i', 'r$i', i, 'answer $i'),
          ],
        ];
        void list(int last) => emit(
          'thread.list_response',
          payload: {
            'command_id': transport.lastThreadsCommandId,
            'threads': [
              {
                'id': 't',
                'latest_run_id': 'r$last',
                'latest_run_seq': last,
                'status': 'completed',
              },
            ],
          },
        );
        vm.selectThread('t');
        emit('run.started', thread: 't', run: 'r1', seq: 1);
        emit(
          'message.delta',
          thread: 't',
          run: 'r1',
          seq: 2,
          payload: {'message_id': 'u1', 'role': 'user', 'delta': 'question 1'},
        );
        emit('run.completed', thread: 't', run: 'r1', seq: 3);
        list(cached);
        emit(
          'thread.messages_response',
          payload: {'thread_id': 't', 'messages': turns(1, cached)},
        );
        final previous = vm.timelineFor('t');
        expect(previous.messages, hasLength(cached * 2));
        transport.commands.clear();
        transport.connect();
        list(latest);
        expect(transport.commands.where((c) => c.startsWith('messages:')), [
          'messages:t:null',
        ]);
        expect(vm.canSend, isFalse);
        emit(
          'thread.messages_response',
          payload: {
            'thread_id': 't',
            'messages': turns(start, latest),
            'has_more': true,
            'next_before_id': 'u$start',
          },
        );
        expect(
          vm.timelineFor('t').messages.keys,
          turns(start, latest).map((row) => row['id']),
        );
        expect(vm.timelineFor('t').events.any((e) => e.runId == 'r1'), isFalse);
        expect(previous.messages.keys.first, 'u1');
        expect(vm.canSend, isTrue);
        vm.loadOlderMessages('t');
        expect(transport.commands.last, 'messages:t:u$start');
        emit(
          'thread.messages_response',
          payload: {'thread_id': 't', 'messages': turns(1, start - 1)},
        );
        expect(
          vm.timelineFor('t').messages.keys,
          turns(1, latest).map((row) => row['id']),
        );
        expect(vm.timelineFor('t').events, hasLength(latest * 2));
        expect(
          buildTimelineItems(vm.timelineFor('t'))
              .whereType<TimelineUserMessage>(),
          hasLength(latest),
        );
        expect(vm.hasOlderMessages('t'), isFalse);
        expect(
          transport.commands.where((c) => c.startsWith('create:')),
          isEmpty,
        );
      },
    );
  }

  test(
    'an unchanged run reloads tools in server order and resets its cursor',
    () {
      Map<String, dynamic> tool(int i) => {
        ...messageRow('tool$i', 'r', 1, 'result $i', role: 'tool'),
        'content_json': [
          {
            'id': 'tool$i',
            'role': 'tool',
            'content': 'result $i',
            'toolCallId': 'call$i',
            'metadata': {'tool_name': 'file.read', 'tool_status': 'completed'},
          },
        ],
      };
      void list() => emit(
        'thread.list_response',
        payload: {
          'command_id': transport.lastThreadsCommandId,
          'threads': [
            {
              'id': 't',
              'latest_run_id': 'r',
              'latest_run_seq': 1,
              'status': 'completed',
            },
          ],
        },
      );
      list();
      vm.selectThread('t');
      for (var i = 1; i <= 2; i++) {
        emit(
          'tool.completed',
          thread: 't',
          run: 'r',
          seq: i,
          payload: {
            'tool_call_id': 'call$i',
            'message_id': 'tool$i',
            'result': 'result $i',
          },
        );
      }
      emit(
        'thread.messages_response',
        payload: {
          'thread_id': 't',
          'messages': [tool(1), tool(2)],
          'has_more': true,
          'next_before_id': 'tool1',
        },
      );
      vm.loadOlderMessages('t');
      final stale = transport.lastMessagesCommandId;
      transport.connect();
      list();
      expect(transport.lastMessagesCommandId, isNot(stale));
      emit(
        'thread.messages_response',
        payload: {
          'thread_id': 't',
          'command_id': stale,
          'messages': [tool(0)],
        },
      );
      expect(vm.canSend, isFalse);
      emit(
        'thread.messages_response',
        payload: {
          'thread_id': 't',
          'messages': [tool(2), tool(3)],
          'has_more': true,
          'next_before_id': 'tool2',
        },
      );
      List<Object?> tools() => vm
          .timelineFor('t')
          .events
          .map((e) => e.payload['message_id'])
          .toList();
      expect(tools(), ['tool2', 'tool3']);
      vm.loadOlderMessages('t');
      expect(transport.commands.last, 'messages:t:tool2');
      emit(
        'thread.messages_response',
        payload: {
          'thread_id': 't',
          'messages': [tool(0), tool(1)],
        },
      );
      expect(tools(), ['tool0', 'tool1', 'tool2', 'tool3']);
    },
  );

  test('interrupted pagination waits for the list and a fresh newest page', () {
    vm.selectThread('t');
    emit(
      'thread.messages_response',
      payload: {
        'thread_id': 't',
        'messages': [messageRow('m2', 'r', 1, 'second')],
        'has_more': true,
        'next_before_id': 'm2',
      },
    );
    vm.loadOlderMessages('t');
    transport.transition(ConnectionPhase.disconnected);
    transport.commands.clear();
    transport.connect();
    vm.selectThread(null);
    vm.selectThread('t');
    expect(transport.commands, ['threads', 'approvals', 'models']);
    expect(vm.timelineFor('t').messages.values, ['second']);
    expect(vm.canRetrySync('t'), isTrue);
    transport.commands.clear();
    vm.retrySync('t');
    vm.retrySync('t');
    expect(transport.commands, isEmpty);
    emit(
      'thread.list_response',
      payload: {
        'command_id': transport.lastThreadsCommandId,
        'threads': [
          {'id': 't'},
        ],
      },
    );
    expect(transport.commands, ['messages:t:null']);
    emit(
      'thread.messages_response',
      payload: {
        'thread_id': 't',
        'messages': [
          messageRow('m1', 'r', 1, 'first', role: 'user'),
          messageRow('m2', 'r', 1, 'second'),
        ],
      },
    );
    expect(vm.timelineFor('t').messages.values, ['first', 'second']);
    expect(vm.canRetrySync('t'), isFalse);
    expect(vm.hasOlderMessages('t'), isFalse);
  });

  test('a failed replay ignores later gaps until a manual retry', () {
    vm.selectThread('t');
    emit('run.started', thread: 't', run: 'r', seq: 1);
    emit('message.delta', thread: 't', run: 'r', seq: 3);
    expect(transport.commands.last, 'replay:r:2:null');
    emit(
      'events.replay_response',
      payload: {
        'command_id': transport.lastReplayCommandId,
        'run_id': 'r',
        'ok': false,
        'error': {'code': 'INTERNAL_ERROR'},
      },
    );
    transport.commands.clear();
    emit('run.completed', thread: 't', run: 'r', seq: 4);
    expect(transport.commands, isEmpty);
    expect(vm.canRetrySync('t'), isTrue);
    vm.retrySync('t');
    vm.retrySync('t');
    expect(transport.commands, ['replay:r:2:null']);
    expect(vm.canRetrySync('t'), isFalse);
  });

  test('a lost create acknowledgement never resubmits the prompt', () {
    vm.createRun('hello');
    final thread = vm.selectedThreadId!;
    final run = vm.activeRunId!;
    transport.transition(ConnectionPhase.disconnected);
    transport.commands.clear();
    transport.connect();
    expect(transport.commands, [
      'threads',
      'approvals',
      'models',
      'replay:$run:1:null',
    ]);
    emit('thread.list_response', payload: {'threads': []});
    emit(
      'events.replay_response',
      payload: {
        'command_id': transport.lastReplayCommandId,
        'run_id': run,
        'ok': false,
        'error': {'code': 'RUN_NOT_FOUND'},
      },
    );
    expect(vm.activeRunId, isNull);
    expect(vm.canRetrySync(thread), isFalse);
    expect(transport.commands.where((c) => c.startsWith('create:')), isEmpty);
    final message = buildTimelineItems(vm.timelineFor(thread))
        .whereType<TimelineUserMessage>()
        .single;
    vm.retryTurn(thread, message);
    expect(transport.commands.last, 'create:hello');
    expect(vm.activeRunId, isNot(run));
    expect(vm.selectedThreadId, thread);
  });

  test('late turns and buffered events cannot displace the active run', () {
    vm.selectThread('t');
    emit('run.started', thread: 't', run: 'a', runSeq: 3, seq: 1);
    emit(
      'message.delta',
      thread: 't',
      run: 'a',
      runSeq: 3,
      seq: 2,
      payload: {'message_id': 'live', 'delta': 'streaming'},
    );
    emit('run.completed', thread: 't', run: 'z', seq: 3);
    final replay = transport.lastReplayCommandId;
    emit(
      'thread.messages_response',
      payload: {
        'thread_id': 't',
        'messages': [messageRow('middle', 'm', 2, 'saved')],
      },
    );
    emit(
      'run.started',
      thread: 't',
      run: 'z',
      seq: 1,
      replay: true,
      commandId: replay,
      createdAt: 999,
    );
    emit(
      'message.delta',
      thread: 't',
      run: 'z',
      seq: 2,
      replay: true,
      commandId: replay,
      payload: {'message_id': 'first', 'delta': 'old'},
    );
    final state = vm.timelineFor('t');
    expect(state.events.map((e) => (e.runSeq, e.seq)), [
      (1, 1),
      (1, 2),
      (1, 3),
      (2, 0),
      (3, 1),
      (3, 2),
    ]);
    expect(vm.activeRunId, 'a');
    expect(state.runStatus, 'running');
    expect(state.isTerminal, isFalse);
    expect(
      buildTimelineItems(state)
          .whereType<TimelineAssistantMessage>()
          .map((m) => (m.text, m.streaming)),
      [('old', false), ('saved', false), ('streaming', true)],
    );
  });

  test('rendering and trace follow active_run_id even when its segment is not last', () {
    vm.selectThread('t');
    emit('run.started', thread: 't', run: 'r', seq: 1);
    emit(
      'message.delta',
      thread: 't',
      run: 'r',
      seq: 2,
      payload: {'message_id': 'live', 'delta': 'partial'},
    );
    emit(
      'thread.messages_response',
      payload: {
        'thread_id': 't',
        'messages': [messageRow('next', 'later', 2, 'saved')],
      },
    );
    final state = vm.timelineFor('t');
    expect(state.activeRunId, 'r');
    expect(state.isTerminal, isFalse);
    expect(buildRunTrace(state).eventCount, 2);
    expect(
      buildTimelineItems(state).whereType<TimelineMetaStarted>().single.live,
      isTrue,
    );
    emit(
      'thread.list_response',
      payload: {
        'threads': [
          {
            'id': 't',
            'active_run_id': null,
            'latest_run_id': 'later',
            'latest_run_seq': 2,
            'status': 'completed',
          },
        ],
      },
    );
    final idle = vm.timelineFor('t');
    expect(idle.activeRunId, isNull);
    expect(idle.isTerminal, isTrue);
    expect(idle.runStatus, 'completed');
    expect(
      buildTimelineItems(idle).whereType<TimelineMetaStarted>().single.live,
      isFalse,
    );
  });

  test(
    'saved messages survive partial replay and uncommitted deltas keep growing',
    () {
      vm.selectThread('t');
      emit('run.started', thread: 't', run: 'r', seq: 1);
      emit(
        'message.delta',
        thread: 't',
        run: 'r',
        seq: 2,
        payload: {'message_id': 'first', 'delta': 'partial'},
      );
      emit(
        'thread.messages_response',
        payload: {
          'thread_id': 't',
          'messages': [
            messageRow('user', 'r', 1, 'question', role: 'user'),
            messageRow('first', 'r', 1, 'full reply', createdAt: 100),
            messageRow('first', 'r', 1, 'full reply', createdAt: 100),
            messageRow('second', 'r', 1, 'next reply'),
          ],
        },
      );
      List<(String, bool)> rendered() =>
          buildTimelineItems(vm.timelineFor('t'))
              .whereType<TimelineAssistantMessage>()
              .map((m) => (m.text, m.streaming))
              .toList();
      expect(rendered(), [('full reply', false), ('next reply', false)]);
      emit(
        'message.completed',
        thread: 't',
        run: 'r',
        seq: 3,
        payload: {'message_id': 'first', 'role': 'assistant'},
      );
      emit(
        'message.delta',
        thread: 't',
        run: 'r',
        seq: 4,
        payload: {'message_id': 'third', 'delta': 'A'},
      );
      emit(
        'message.delta',
        thread: 't',
        run: 'r',
        seq: 4,
        payload: {'message_id': 'third', 'delta': 'A'},
      );
      emit(
        'message.delta',
        thread: 't',
        run: 'r',
        seq: 5,
        payload: {'message_id': 'third', 'delta': 'B'},
      );
      final state = vm.timelineFor('t');
      expect(state.messages, {
        'user': 'question',
        'first': 'full reply',
        'second': 'next reply',
        'third': 'AB',
      });
      expect(rendered(), [
        ('full reply', false),
        ('next reply', false),
        ('AB', true),
      ]);
      expect(state.events.where((e) => e.seq > 0).map((e) => e.seq), [
        1,
        2,
        3,
        4,
        5,
      ]);
      expect(
        state.events.where((e) => e.type == 'message.completed').length,
        3,
      );
      expect(state.seenEventIds.length, 5);
    },
  );

  test('the first history page gates new turns and retries', () {
    vm.selectThread('t');
    expect(vm.canSend, isFalse);
    vm.createRun('too early');
    expect(vm.activeRunId, isNull);
    expect(vm.timelineFor('t').events, isEmpty);
    emit(
      'error',
      payload: {'thread_id': 't', 'command_type': 'thread.messages'},
    );
    vm.createSkillRun('still blocked');
    expect(vm.canSend, isFalse);
    vm.retrySync('t');
    expect(vm.canSend, isFalse);
    emit(
      'thread.messages_response',
      payload: {
        'thread_id': 't',
        'messages': [messageRow('user', 'old', 1, 'past', role: 'user')],
      },
    );
    expect(vm.canSend, isTrue);
    final message = buildTimelineItems(vm.timelineFor('t'))
        .whereType<TimelineUserMessage>()
        .single;
    expect(vm.canRetryTurn('t', message), isTrue);
    vm.selectThread('other');
    vm.retryTurn('t', message);
    expect(vm.selectedThreadId, 'other');
    expect(vm.activeRunId, isNull);
    vm.selectThread('t');
    transport.transition(ConnectionPhase.disconnected);
    expect(vm.canSend, isFalse);
    vm.retryTurn('t', message);
    vm.createRun('offline');
    transport.connect();
    expect(transport.commands.where((c) => c.startsWith('create:')), isEmpty);
    expect(vm.canSend, isFalse);
    vm.retryTurn('t', message);
    expect(transport.lastCreate, isNull);
    emit(
      'thread.list_response',
      payload: {
        'command_id': transport.lastThreadsCommandId,
        'threads': [
          {'id': 't'},
        ],
      },
    );
    expect(vm.canSend, isFalse);
    emit(
      'thread.messages_response',
      payload: {
        'thread_id': 't',
        'messages': [messageRow('user', 'old', 1, 'past', role: 'user')],
      },
    );
    expect(vm.canSend, isTrue);
    vm.createRun('ready');
    expect(transport.commands.last, 'create:ready');
    expect(vm.canSend, isFalse);
  });

  test(
    'a recent page beyond the replay prefix preserves message and tool order',
    () {
      vm.selectThread('t');
      emit('run.started', thread: 't', run: 'r', seq: 1);
      emit(
        'message.delta',
        thread: 't',
        run: 'r',
        seq: 2,
        payload: {'message_id': 'earlier', 'delta': 'before'},
      );
      emit(
        'message.completed',
        thread: 't',
        run: 'r',
        seq: 3,
        payload: {'message_id': 'earlier'},
      );
      const tool = {'tool_name': 'file.read', 'tool_call_id': 'call'};
      emit('tool.started', thread: 't', run: 'r', seq: 4, payload: tool);
      emit(
        'thread.messages_response',
        payload: {
          'thread_id': 't',
          'has_more': true,
          'next_before_id': 'result',
          'messages': [
            {
              ...messageRow('result', 'r', 1, 'summary', role: 'tool'),
              'content_json': [
                {
                  'id': 'result',
                  'role': 'tool',
                  'content': 'summary',
                  'toolCallId': tool['tool_call_id'],
                  'metadata': {...tool, 'tool_status': 'completed'},
                },
              ],
            },
            messageRow('later', 'r', 1, 'after'),
          ],
        },
      );
      final items = buildTimelineItems(vm.timelineFor('t'));
      expect(items.whereType<TimelineAssistantMessage>().map((m) => m.text), [
        'before',
        'after',
      ]);
      expect(
        items.whereType<TimelineProcess>().single.steps.single.status,
        ProcessStepStatus.done,
      );
      emit(
        'tool.completed',
        thread: 't',
        run: 'r',
        seq: 5,
        payload: {...tool, 'message_id': 'result', 'result': 'full result'},
      );
      final events = vm.timelineFor('t').events;
      expect(
        events
            .where((e) => e.type == 'tool.completed')
            .single
            .payload['result'],
        'full result',
      );
    },
  );

  test('late replay after thread deletion cannot reopen the timeline', () {
    emit(
      'thread.list_response',
      payload: {
        'threads': [
          {'id': 't', 'active_run_id': 'r'},
        ],
      },
    );
    vm.selectThread('t');
    final page = transport.lastReplayCommandId;
    emit('thread.deleted', payload: {'thread_id': 't'});
    emit(
      'run.started',
      thread: 't',
      run: 'r',
      seq: 1,
      replay: true,
      commandId: page,
    );
    emit(
      'events.replay_response',
      payload: {
        'command_id': page,
        'run_id': 'r',
        'ok': true,
        'has_more': true,
        'next_from_seq': 2,
        'through_seq': 7,
      },
    );
    expect(vm.selectedThreadId, isNull);
    expect(vm.timelineFor('t').events, isEmpty);
    expect(transport.commands, isNot(contains('replay:r:2:7')));
  });

  test('paired device rejection releases the selected execution', () {
    vm.createRun('remote');
    final thread = vm.selectedThreadId!;
    emit(
      'device.command_rejected',
      payload: {
        'thread_id': thread,
        'run_id': vm.activeRunId,
        'command_type': 'device.command',
        'error': 'not_paired',
      },
    );
    expect(vm.activeRunId, isNull);
    expect(vm.timelineFor(thread).pendingTurn?.message, 'not_paired');
  });

  test(
    'reconnect pages use a fixed watermark, dedupe live events and close a gap',
    () {
      emit(
        'thread.list_response',
        payload: {
          'threads': [
            {'id': 't', 'active_run_id': 'r'},
          ],
        },
      );
      vm.selectThread('t');
      expect(transport.commands.last, 'replay:r:1:null');
      final first = transport.lastReplayCommandId;
      emit(
        'run.started',
        run: 'r',
        thread: 't',
        seq: 1,
        replay: true,
        commandId: first,
      );
      void delta(int seq, String text, {String? commandId}) {
        emit(
          'message.delta',
          run: 'r',
          thread: 't',
          seq: seq,
          payload: {'message_id': 'm', 'delta': text},
          replay: commandId != null,
          commandId: commandId,
        );
      }

      delta(4, 'C');
      delta(2, 'A', commandId: first);
      delta(2, 'A');
      expect(vm.timelineFor('t').messages['m'], 'A');
      void receipt(String? commandId, bool more) => emit(
        'events.replay_response',
        payload: {
          'command_id': commandId,
          'run_id': 'r',
          'ok': true,
          'has_more': more,
          'from_seq': more ? 1 : 3,
          'high_watermark': 4,
          'last_returned_seq': more ? 2 : 4,
          'returned_count': 2,
          'through_seq': 4,
          'next_from_seq': more ? 3 : 5,
        },
      );
      receipt('stale', true);
      expect(transport.lastReplayCommandId, first);
      receipt(first, true);
      expect(transport.commands.last, 'replay:r:3:4');
      final second = transport.lastReplayCommandId;
      delta(3, 'B', commandId: second);
      delta(4, 'C', commandId: second);
      receipt(second, false);
      expect(vm.timelineFor('t').messages['m'], 'ABC');
      expect(vm.timelineFor('t').events.map((e) => e.seq), [1, 2, 3, 4]);
      transport.commands.clear();
      transport.transition(ConnectionPhase.disconnected);
      transport.connect();
      expect(transport.commands, contains('replay:r:5:null'));
      expect(
        transport.commands.where((c) => c.startsWith('messages:')),
        isEmpty,
      );
      expect(transport.commands.where((c) => c.startsWith('create:')), isEmpty);
    },
  );

  test('background run does not change selection or approval target', () {
    vm.selectThread('selected');
    emit('run.started', thread: 'other', run: 'r', seq: 1);
    expect(vm.selectedThreadId, 'selected');
    expect(vm.activeRunId, isNull);
    emit(
      'approval.list_response',
      payload: {
        'approvals': [
          {
            'id': 'a',
            'thread_id': 'other',
            'run_id': 'r',
            'tool_call_id': 'tc',
          },
        ],
      },
    );
    vm.resolveApproval('a', 'approved');
    expect(transport.commands.last, 'approval:r:tc:a:approved');
    vm.selectThread('other');
    expect(vm.activeRunId, 'r');
    emit(
      'approval.requested',
      thread: 'other',
      run: 'r',
      seq: 2,
      payload: {'approval_id': 'b', 'tool_call_id': 'second'},
    );
    vm.resolveApproval('b', 'denied');
    expect(transport.commands.last, 'approval:r:second:b:denied');
  });

  test('only confirmed deletion or cleanup evicts conversation state', () {
    emit(
      'thread.list_response',
      payload: {
        'threads': [
          {'id': 'old'},
          {'id': 'keep'},
        ],
      },
    );
    emit(
      'message.delta',
      thread: 'old',
      run: 'r',
      seq: 1,
      payload: {'message_id': 'm', 'role': 'user', 'delta': 'old content'},
    );
    vm.selectThread('old');
    vm.renameThread('old', ' new name ');
    expect(transport.commands.last, 'thread.rename:old:new name');
    vm.deleteThread('old');
    expect(transport.commands.last, 'delete:old');
    emit(
      'thread.history_removed',
      payload: {
        'thread_ids': ['old'],
      },
      replay: true,
    );
    expect(vm.selectedThreadId, 'old');
    expect(vm.timelineFor('old').messages['m'], 'old content');
    emit('thread.deleted', payload: {'thread_id': 'old'});
    expect(vm.selectedThreadId, isNull);
    expect(vm.timelineFor('old').events, isEmpty);
    expect(vm.threads.single['id'], 'keep');
    emit(
      'thread.history_removed',
      payload: {
        'thread_ids': ['keep'],
      },
    );
    expect(vm.threads, isEmpty);
  });
}
