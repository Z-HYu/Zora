import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/features/runs/run_providers.dart';

import '../../support/fake_agent_transport.dart';

void main() {
  late FakeAgentTransport transport;
  late ProviderContainer container;
  late RunProjection notifier;
  RunsSnapshot snapshot() => container.read(runProjectionProvider);

  setUp(() {
    transport = FakeAgentTransport();
    container = ProviderContainer(
      overrides: [agentTransportProvider.overrideWithValue(transport)],
    );
    notifier = container.read(runProjectionProvider.notifier)..start();
    transport.connect();
  });
  tearDown(() {
    container.dispose();
    transport.dispose();
  });

  void event(
    String type,
    Map<String, dynamic> payload, {
    String thread = 'a',
    int seq = 0,
    String? id,
    String? command,
  }) {
    transport.emit(
      ZoraEvent(
        type: type,
        eventId: id ?? '$thread-$seq',
        seq: seq,
        threadId: seq == 0 ? null : thread,
        runId: seq == 0 ? null : 'r-$thread',
        runSeq: seq == 0 ? null : 1,
        createdAt: 1,
        source: 'agent',
        scope: 'local',
        payload: payload,
        commandId: command,
        isReplay: command != null,
      ),
    );
  }

  void delta(String thread, int seq, {String? id, String? command}) {
    event(
      'message.delta',
      {'message_id': 'm', 'delta': '$seq'},
      thread: thread,
      seq: seq,
      id: id,
      command: command,
    );
  }

  test(
    'the bridge and selectors share a single writer even with no page',
    () async {
      final vm = container.read(runBindingProvider).viewModel;
      vm.start();
      final key = (scope: snapshot().scope, threadId: 'a');
      final provider = threadTimelineProvider(key);
      var updates = 0;
      final subscription = container.listen(provider, (_, _) => updates++);
      delta('a', 1);
      final first = snapshot();
      expect(subscription.read(), same(vm.timelineFor('a')));
      expect(updates, 1);
      delta('a', 1);
      delta('b', 1);
      expect(updates, 1);
      expect(first.timelineFor('a').messages, {'m': '1'});
      expect(first.byThread.containsKey('b'), isFalse);
      expect(() => first.byThread.clear(), throwsUnsupportedError);
      expect(() => first.byThread['a']!.runs.clear(), throwsUnsupportedError);
      subscription.close();
      await container.pump();
      expect(container.read(provider.exists), isFalse);
      delta('a', 2);
      expect(first.timelineFor('a').messages, {'m': '1'});
      expect(container.read(provider).messages, {'m': '12'});
      expect(transport.eventListens, 1);
      expect(transport.commands, ['threads', 'approvals', 'models']);
      transport.changeRunScope();
      delta('a', 1);
      expect(container.read(provider).events, isEmpty);
      expect(snapshot().timelineFor('a').messages, {'m': '1'});
    },
  );

  test('one gap closure publishes all newly contiguous events together', () {
    delta('a', 1);
    delta('a', 4);
    delta('a', 3);
    final id = transport.lastReplayCommandId;
    final published = <RunsSnapshot>[];
    container.listen(runProjectionProvider, (_, value) => published.add(value));
    delta('a', 2, command: id);
    expect(published.single.timelineFor('a').messages, {'m': '1234'});
    expect(published.single.byThread['a']!.runs['r-a']!.cursor, 4);
    expect(transport.commands.where((c) => c.startsWith('replay:')), [
      'replay:r-a:2:null',
    ]);
    delta('a', 4, id: 'conflict');
    expect(
      snapshot().byThread['a']!.runs['r-a']!.errorCode,
      'SEQUENCE_CONFLICT',
    );
    notifier.retrySync('a');
    expect(transport.commands.last, 'replay:r-a:5:null');
  });

  test(
    'a confirmed empty replay is ready and does not loop on list refresh',
    () {
      final rows = [
        {'id': 'a', 'active_run_id': 'r-a'},
      ];
      event('thread.list_response', {'threads': rows});
      notifier.selectThread('a');
      event('events.replay_response', {
        'run_id': 'r-a',
        'command_id': transport.lastReplayCommandId,
        'ok': true,
        'from_seq': 1,
        'through_seq': 0,
        'high_watermark': 0,
        'next_from_seq': 1,
        'last_returned_seq': null,
        'returned_count': 0,
        'has_more': false,
      });
      event('thread.list_response', {'threads': rows});
      final run = snapshot().byThread['a']!.runs['r-a']!;
      expect(run.phase, RunSyncPhase.ready);
      expect(run.throughSeq, 0);
      expect(run.cursor, 0);
      expect(
        transport.commands.where((c) => c.startsWith('replay:')),
        hasLength(1),
      );
      final summary = snapshot().workspace.threads.single;
      rows.single['id'] = 'changed';
      expect(summary['id'], 'a');
      expect(() => summary.clear(), throwsUnsupportedError);
    },
  );

  test('deleted IDs stay retired for the current scope', () {
    event('thread.deleted', {'thread_id': 'a'});
    transport.commands.clear();
    event('run.started', {}, seq: 1);
    expect(transport.commands, isEmpty);
    event('thread.created', {'thread_id': 'a'});
    event('thread.list_response', {
      'command_id': transport.lastThreadsCommandId,
      'threads': [
        {'id': 'a'},
      ],
    });
    notifier.selectThread('a');
    expect(snapshot().selectedThreadId, isNull);
    expect(snapshot().workspace.threads, isEmpty);
    expect(snapshot().byThread, isEmpty);
  });

  test('reconnect evicts offline deletions and keeps other cached threads', () {
    final vm = container.read(runBindingProvider).viewModel;
    event('thread.list_response', {
      'command_id': transport.lastThreadsCommandId,
      'threads': [
        {'id': 'a'},
        {'id': 'b'},
        {'id': 'c'},
      ],
    });
    for (final thread in ['b', 'a']) {
      notifier.selectThread(thread);
      event('thread.messages_response', {
        'command_id': transport.lastMessagesCommandId,
        'thread_id': thread,
        'messages': [],
        'has_more': false,
      });
      delta(thread, 1);
    }
    event('approval.list_response', {
      'approvals': [
        {'id': 'old', 'thread_id': 'a'},
        {'id': 'valid', 'thread_id': 'b'},
      ],
    });
    event('run.list_response', {
      'thread_id': 'a',
      'runs': [
        {'id': 'r-a'},
      ],
    });
    expect(vm.canSend, isTrue);
    final old = transport.lastThreadsCommandId!;
    transport.connect();
    expect(vm.canSend, isFalse);
    vm.createRun('blocked', threadId: 'a');
    expect(transport.lastCreate, isNull);
    event('thread.list_response', {'command_id': old, 'threads': []});
    event('thread.list_response', {'threads': []});
    expect(vm.selectedThreadId, 'a');
    expect(vm.threads, hasLength(3));
    expect(vm.canSend, isFalse);
    event('thread.list_response', {
      'command_id': transport.lastThreadsCommandId,
      'threads': [
        {'id': 'b'},
      ],
    });
    expect(vm.selectedThreadId, isNull);
    expect(snapshot().runRows, isEmpty);
    expect(snapshot().byThread.keys, ['b']);
    expect(vm.approvals.single['id'], 'valid');
    expect(vm.threads.single['id'], 'b');
    expect(vm.timelineFor('b').messages, {'m': '1'});
    vm.createRun('late', threadId: 'a');
    expect(transport.lastCreate, isNull);
    notifier.selectThread('c');
    expect(vm.selectedThreadId, isNull);
    delta('a', 2);
    expect(snapshot().byThread.keys, ['b']);
    notifier.selectThread('b');
    expect(vm.canSend, isFalse);
    event('thread.messages_response', {
      'command_id': transport.messageCommandIds['b'],
      'thread_id': 'b',
      'messages': [],
      'has_more': false,
    });
    expect(vm.canSend, isTrue);
  });

  test('reconnect checks every cached conversation even after switching', () {
    notifier.selectThread('a');
    event('thread.messages_response', {
      'command_id': transport.lastMessagesCommandId,
      'thread_id': 'a',
      'messages': [],
      'has_more': false,
    });
    notifier.selectThread(null);
    transport.connect();
    expect(snapshot().canSend, isTrue);
    notifier.selectThread('a');
    expect(snapshot().canSend, isFalse);
    final request = transport.lastThreadsCommandId!;
    event('thread.list_response', {
      'command_id': request,
      'threads': [
        {'title': 'no id'},
      ],
    });
    expect(snapshot().selectedThreadId, 'a');
    expect(snapshot().canSend, isFalse);
    expect(snapshot().byThread['a']!.canRetry, isTrue);
    notifier.retrySync('a');
    final retry = transport.lastThreadsCommandId!;
    expect(retry, isNot(request));
    event('thread.list_response', {'command_id': request, 'threads': []});
    expect(snapshot().selectedThreadId, 'a');
    event('thread.list_response', {
      'command_id': retry,
      'threads': [
        {'id': 'a'},
      ],
    });
    expect(snapshot().canSend, isFalse);
    event('thread.messages_response', {
      'command_id': transport.messageCommandIds['a'],
      'thread_id': 'a',
      'messages': [],
      'has_more': false,
    });
    expect(snapshot().canSend, isTrue);
  });

  test('a corrupt or foreign message page cannot authorize a turn', () {
    notifier.selectThread('a');
    for (final row in [
      {'thread_id': 'unrelated'},
      {'thread_id': 'a', 'id': 'bad', 'run_id': 'r', 'content_json': '{'},
    ]) {
      event('thread.messages_response', {
        'command_id': transport.lastMessagesCommandId,
        'thread_id': 'a',
        'messages': [row],
        'has_more': false,
      });
      expect(snapshot().canSend, isFalse);
      expect(snapshot().byThread['a']!.canRetry, isTrue);
      notifier.retrySync('a');
    }
  });

  for (final terminalIsReplay in [true, false]) {
    final origin = terminalIsReplay ? 'replay' : 'live';
    test('a terminal $origin event beyond the replay receipt boundary', () {
      event('thread.list_response', {
        'threads': [
          {'id': 'a', 'active_run_id': 'r-a'},
        ],
      });
      notifier.selectThread('a');
      event('thread.messages_response', {
        'command_id': transport.lastMessagesCommandId,
        'thread_id': 'a',
        'messages': [],
        'has_more': false,
      });
      final request = transport.lastReplayCommandId!;
      event('run.started', {}, seq: 1, command: request);
      event('run.started', {}, seq: 1, command: request);
      event(
        'run.completed',
        {},
        seq: 2,
        command: terminalIsReplay ? request : null,
      );
      event('events.replay_response', {
        'run_id': 'r-a',
        'command_id': request,
        'ok': true,
        'from_seq': 1,
        'through_seq': 1,
        'high_watermark': 1,
        'returned_count': 1,
        'last_returned_seq': 1,
        'next_from_seq': 2,
        'has_more': false,
      });
      final thread = snapshot().byThread['a']!;
      expect(thread.canSend, !terminalIsReplay);
      expect(thread.canRetry, terminalIsReplay);
      expect(thread.runs['r-a']!.cursor, 2);
      expect(
        thread.runs['r-a']!.errorCode,
        terminalIsReplay ? 'INVALID_REPLAY_RECEIPT' : null,
      );
    });
  }

  test('a live event cannot stand in for a missing replay frame', () {
    delta('a', 1);
    delta('a', 3);
    final id = transport.lastReplayCommandId!;
    delta('a', 2, command: id);
    event('events.replay_response', {
      'run_id': 'r-a',
      'command_id': id,
      'ok': true,
      'from_seq': 2,
      'through_seq': 4,
      'high_watermark': 4,
      'returned_count': 2,
      'last_returned_seq': 3,
      'next_from_seq': 4,
      'has_more': true,
    });
    expect(transport.lastReplayCommandId, id);
    expect(snapshot().byThread['a']!.canRetry, isTrue);
  });

  test('a gap beyond a fixed snapshot requests its own contiguous tail', () {
    delta('a', 1);
    delta('a', 3);
    final id = transport.lastReplayCommandId;
    delta('a', 2, command: id);
    delta('a', 3, command: id);
    delta('a', 5);
    event('events.replay_response', {
      'run_id': 'r-a',
      'command_id': id,
      'ok': true,
      'from_seq': 2,
      'through_seq': 3,
      'high_watermark': 3,
      'returned_count': 2,
      'last_returned_seq': 3,
      'next_from_seq': 4,
      'has_more': false,
    });
    expect(transport.commands.last, 'replay:r-a:4:null');
    expect(
      snapshot().byThread['a']!.runs['r-a']!.phase,
      RunSyncPhase.replaying,
    );
  });
  test(
    'first live delta before history restores the active run from replay',
    () {
      notifier.selectThread('a');
      delta('a', 40);
      expect(transport.commands.last, 'replay:r-a:1:null');
      final request = transport.lastReplayCommandId;
      event('thread.messages_response', {
        'command_id': transport.lastMessagesCommandId,
        'thread_id': 'a',
        'messages': [],
        'has_more': false,
      });
      expect(snapshot().canSend, isFalse);
      event('run.started', {}, seq: 1, command: request);
      for (var i = 2; i <= 40; i++) {
        delta('a', i, command: request);
      }
      event('events.replay_response', {
        'run_id': 'r-a',
        'command_id': request,
        'ok': true,
        'from_seq': 1,
        'through_seq': 40,
        'high_watermark': 40,
        'returned_count': 40,
        'last_returned_seq': 40,
        'next_from_seq': 41,
        'has_more': false,
      });
      final result = snapshot();
      expect(
        result.timelineFor('a').events.map((e) => e.seq),
        List.generate(40, (i) => i + 1),
      );
      expect(result.timelineFor('a').activeRunId, 'r-a');
      expect(result.canSend, isFalse);
      event('run.completed', {}, seq: 41);
      expect(snapshot().canSend, isTrue);
    },
  );
}
