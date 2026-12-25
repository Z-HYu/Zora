import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/agent_transport.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/features/runs/run_repository.dart';
import 'package:zora_flutter/features/runs/run_view_model.dart';
import 'package:zora_flutter/features/runs/widgets/timeline_builder.dart';

import '../../support/fake_agent_transport.dart';

void main() {
  late FakeAgentTransport transport;
  late RunViewModel vm;

  setUp(() {
    transport = FakeAgentTransport();
    vm = RunViewModel(repository: RunRepository(client: transport))..start();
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
    int seq = 0,
    bool replay = false,
    String? commandId,
  }) {
    transport.emit(
      ZoraEvent(
        eventId: id ?? '$run-$seq',
        type: type,
        threadId: thread,
        runId: run,
        seq: seq,
        createdAt: seq,
        source: 'system',
        scope: 'local',
        payload: payload,
        isReplay: replay,
        commandId: commandId,
      ),
    );
  }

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
    emit('run.started', thread: thread, run: next, seq: 1);
    expect(
      vm
          .timelineFor(thread)
          .events
          .where((e) => e.seq == 1)
          .map((e) => e.runId),
      [first, next],
    );
    expect(vm.timelineFor(thread).messages.values, ['hello', 'again']);
    vm.cancelRun(next);
    expect(transport.commands.last, 'cancel:$next');
    expect(vm.activeRunId, next);
    emit('run.cancelled', thread: thread, run: next, seq: 2);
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
    expect(vm.timelineFor(thread).events.last.payload['error'], 'rejected');
    vm.createRun('retry');
    expect(vm.activeRunId, isNot(run));
  });

  test('thread history loads ascending pages and preserves a live turn', () {
    Map<String, dynamic> row(String id, String run, String role, String text) =>
        {
          'id': id,
          'thread_id': 't',
          'run_id': run,
          'role': role,
          'content_json': jsonEncode({'text': text}),
          'created_at': 1,
        };
    emit(
      'thread.list_response',
      payload: {
        'threads': [
          {'id': 't', 'title': 'chat'},
        ],
      },
    );
    vm.selectThread('t');
    vm.loadTimeline('t');
    expect(transport.commands.where((c) => c.startsWith('messages:')), [
      'messages:t:null',
    ]);
    emit('run.started', thread: 't', run: 'current', seq: 1);
    emit(
      'message.delta',
      thread: 't',
      run: 'current',
      seq: 2,
      payload: {'message_id': 'm3', 'role': 'user', 'delta': 'new'},
    );
    emit(
      'thread.messages_response',
      payload: {
        'thread_id': 't',
        'messages': [
          row('m2', 'prior', 'assistant', 'reply'),
          row('m3', 'current', 'user', 'new'),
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
        'messages': [row('m1', 'prior', 'user', 'original')],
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
    transport.transition(ConnectionPhase.reconnecting);
    transport.transition(ConnectionPhase.connected);
    expect(transport.commands, contains('replay:current:3:null'));
    final resume = transport.lastReplayCommandId;
    emit(
      'thread.list_response',
      payload: {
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
    emit(
      'thread.messages_response',
      payload: {
        'thread_id': 't',
        'messages': [
          row('m3', 'current', 'user', 'new'),
          row('m4', 'current', 'assistant', 'completed offline'),
        ],
        'has_more': true,
        'next_before_id': 'm3',
      },
    );
    emit(
      'message.delta',
      thread: 't',
      run: 'current',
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
      seq: 4,
      replay: true,
      commandId: resume,
    );
    emit(
      'events.replay_response',
      payload: {
        'command_id': resume,
        'run_id': 'current',
        'ok': true,
        'has_more': false,
      },
    );
    expect(vm.activeRunId, isNull);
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
    expect(vm.timelineFor(thread).events.last.payload['error'], 'not_paired');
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
      transport.transition(ConnectionPhase.reconnecting);
      transport.transition(ConnectionPhase.connected);
      expect(transport.commands, contains('replay:r:5:null'));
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
