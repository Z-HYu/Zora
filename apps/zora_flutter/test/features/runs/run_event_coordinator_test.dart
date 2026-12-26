import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/features/runs/run_providers.dart';
import 'package:zora_flutter/features/runs/thread_timeline.dart';

import '../../support/fake_agent_transport.dart';

class _Session {
  final transport = FakeAgentTransport();
  late final container = ProviderContainer(
    overrides: [agentTransportProvider.overrideWithValue(transport)],
  );
  late final notifier = container.read(runProjectionProvider.notifier);
  late final vm = container.read(runBindingProvider).viewModel;

  _Session() {
    notifier.start();
    transport.connect();
  }

  RunsSnapshot get snapshot => container.read(runProjectionProvider);
  ThreadSnapshot get thread => snapshot.byThread['t']!;
  RunSyncState get run => thread.runs['r']!;
  String get replayId => transport.lastReplayCommandId!;
  String get historyId => transport.lastMessagesCommandId!;

  Completer<bool> reconnectDuringCreate() {
    vm.selectThread('t');
    history(historyId);
    final dispatch = Completer<bool>();
    transport.createRunResult = dispatch.future;
    vm.createRun('hello');
    transport.connect();
    return dispatch;
  }

  void openActive() {
    control('thread.list_response', {
      'command_id': transport.lastThreadsCommandId,
      'threads': [
        {'id': 't', 'active_run_id': 'r', 'latest_run_id': 'r'},
      ],
    });
    notifier.selectThread('t');
  }

  void control(String type, Map<String, Object?> payload) {
    transport.emit(
      ZoraEvent(
        eventId: type,
        type: type,
        seq: 0,
        createdAt: 1,
        source: 'system',
        scope: 'local',
        payload: payload,
      ),
    );
  }

  void history(String commandId) => control('thread.messages_response', {
    'command_id': commandId,
    'thread_id': 't',
    'messages': [],
    'has_more': false,
  });

  void missingRun(String commandId, String runId) =>
      control('events.replay_response', {
        'command_id': commandId,
        'run_id': runId,
        'ok': false,
        'error': {'code': 'RUN_NOT_FOUND'},
      });

  void lifecycle(String runId, String type, {String? commandId, int seq = 1}) {
    transport.emit(
      ZoraEvent(
        eventId: '$runId-$seq',
        type: type,
        threadId: 't',
        runId: runId,
        runSeq: 1,
        seq: seq,
        createdAt: seq,
        source: 'system',
        scope: 'local',
        payload: const {},
        isReplay: commandId != null,
        commandId: commandId,
      ),
    );
  }

  void delta(
    String? commandId, {
    String thread = 't',
    String run = 'r',
    int seq = 1,
  }) {
    transport.emit(
      ZoraEvent(
        eventId: '$run-$seq',
        type: 'message.delta',
        threadId: thread,
        runId: run,
        runSeq: 1,
        seq: seq,
        createdAt: seq,
        source: 'agent',
        scope: 'local',
        payload: {'message_id': 'm', 'delta': '$seq'},
        commandId: commandId,
        isReplay: commandId != null,
      ),
    );
  }

  void receipt(String commandId, {String run = 'r', int seq = 1}) =>
      control('events.replay_response', {
        'command_id': commandId,
        'run_id': run,
        'ok': true,
        'from_seq': seq,
        'through_seq': seq,
        'high_watermark': seq,
        'last_returned_seq': seq,
        'next_from_seq': seq + 1,
        'returned_count': 1,
        'has_more': false,
      });
}

void main() {
  const timeout = Duration(seconds: 31);

  // Construct and dispose the subscriptions in the same fake clock as pump.
  void scenario(
    String name,
    Future<void> Function(WidgetTester, _Session) check,
  ) {
    testWidgets(name, (tester) async {
      final session = _Session();
      try {
        await check(tester, session);
      } finally {
        session.container.dispose();
        session.transport.dispose();
      }
    });
  }

  scenario('replay events require the owning thread, run and request', (
    tester,
    s,
  ) async {
    s.delta('orphan');
    expect(s.snapshot.byThread, isEmpty);
    s.openActive();
    s.history(s.historyId);
    final id = s.replayId;
    final before = s.snapshot;
    s.transport.commands.clear();
    s.delta(id, thread: 'other');
    s.delta(id, run: 'other');
    s.delta('stale');
    s.receipt(id, run: 'other');
    s.receipt('stale');
    expect(s.snapshot, same(before));
    expect(s.run.phase, RunSyncPhase.replaying);
    expect(s.run.cursor, 0);
    s.delta(id);
    s.receipt(id);
    expect(s.run.phase, RunSyncPhase.ready);
    expect(s.run.cursor, 1);
    expect(s.thread.timeline.messages, {'m': '1'});
    s.delta(id, seq: 2);
    s.receipt(id);
    expect(s.run.cursor, 1);
    expect(s.transport.commands, isEmpty);
  });

  scenario('a new identity can reuse IDs without inheriting old reads', (
    tester,
    s,
  ) async {
    s.openActive();
    final oldScope = s.snapshot.scope;
    final oldReplay = s.replayId;
    final oldHistory = s.historyId;
    s.delta(oldReplay);
    await tester.pump(const Duration(seconds: 10));
    s.transport.changeRunScope();
    expect(s.snapshot.scope, isNot(oldScope));
    expect(s.snapshot.selectedThreadId, isNull);
    expect(s.snapshot.byThread, isEmpty);
    expect(s.snapshot.workspace.threads, isEmpty);
    s.openActive();
    expect(s.replayId, isNot(oldReplay));
    expect(s.historyId, isNot(oldHistory));
    s.delta(oldReplay);
    s.receipt(oldReplay);
    s.history(oldHistory);
    await tester.pump(const Duration(seconds: 21));
    expect(s.thread.history, HistoryPageState.loading);
    expect(s.thread.timeline.events, isEmpty);
    expect(s.run.phase, RunSyncPhase.replaying);
    s.history(s.historyId);
    s.delta(s.replayId);
    s.receipt(s.replayId);
    expect(s.run.phase, RunSyncPhase.ready);
    expect(s.thread.timeline.messages, {'m': '1'});
  });

  for (final receiptFirst in [false, true]) {
    final order = receiptFirst ? 'before' : 'after';
    scenario('RUN_NOT_FOUND $order dispatch failure releases the turn', (
      tester,
      s,
    ) async {
      final dispatch = s.reconnectDuringCreate();
      final runId = s.vm.activeRunId!;
      final replayId = s.replayId;
      s.control('thread.list_response', {
        'command_id': s.transport.lastThreadsCommandId,
        'threads': [
          {'id': 't'},
        ],
      });
      s.history(s.historyId);
      expect(s.thread.runs[runId]?.phase, RunSyncPhase.replaying);
      expect(s.vm.canSend, isFalse);

      if (receiptFirst) s.missingRun(replayId, runId);
      dispatch.complete(false);
      await tester.pump();
      final failed = s.snapshot;
      if (!receiptFirst) s.missingRun(replayId, runId);
      s.delta(replayId, run: runId);
      await tester.pump(timeout);

      expect(s.vm.canSend, isTrue);
      expect(s.vm.canRetrySync('t'), isFalse);
      expect(s.thread.runs, isEmpty);
      expect(s.snapshot, same(failed));
      expect(s.thread.timeline.messages, isEmpty);
      expect(s.thread.timeline.events, isEmpty);
      expect(s.thread.timeline.pendingTurn?.turn?.text, 'hello');
      expect(s.thread.timeline.pendingTurn?.failed, isTrue);
      expect(s.transport.commands.where((c) => c.startsWith('create:')), [
        'create:hello',
      ]);

      s.transport.createRunResult = true;
      s.vm.createRun('retry');
      expect(s.transport.commands.last, 'create:retry');
      expect(s.vm.activeRunId, isNot(runId));
    });

    scenario('RUN_NOT_FOUND $order dispatch failure preserves another run', (
      tester,
      s,
    ) async {
      final dispatch = s.reconnectDuringCreate();
      final pending = s.vm.activeRunId!;
      final request = s.replayId;
      s.control('thread.list_response', {
        'command_id': s.transport.lastThreadsCommandId,
        'threads': [
          {
            'id': 't',
            'active_run_id': 'r',
            'latest_run_id': 'r',
            'latest_run_seq': 1,
            'status': 'running',
          },
        ],
      });
      s.history(s.historyId);
      if (receiptFirst) s.missingRun(request, pending);
      dispatch.complete(false);
      await tester.pump();
      if (!receiptFirst) s.missingRun(request, pending);

      expect(s.vm.activeRunId, 'r');
      expect(s.vm.canSend, isFalse);
      expect(s.snapshot.workspace.threads.single['status'], 'running');
      expect(s.thread.runs.keys, ['r']);
      expect(s.run.phase, RunSyncPhase.replaying);
      expect(s.transport.commands.where((c) => c.startsWith('replay:')), [
        'replay:$pending:1:null',
        'replay:r:1:null',
      ]);
      s.lifecycle('r', 'run.started', commandId: s.replayId);
      s.receipt(s.replayId);
      expect(s.vm.canSend, isFalse);
      s.lifecycle('r', 'run.completed', seq: 2);
      expect(s.vm.canSend, isTrue);
    });
  }

  scenario('a first replayed cancellation releases the pending creation', (
    tester,
    s,
  ) async {
    final dispatch = s.reconnectDuringCreate();
    final runId = s.vm.activeRunId!;
    final request = s.replayId;
    s.control('thread.list_response', {
      'command_id': s.transport.lastThreadsCommandId,
      'threads': [
        {'id': 't', 'active_run_id': runId},
      ],
    });
    s.history(s.historyId);
    s.lifecycle(runId, 'run.cancelled', commandId: request);
    expect(s.vm.activeRunId, isNull);
    expect(s.vm.canSend, isFalse);
    s.receipt(request, run: runId);
    dispatch.complete(false);
    await tester.pump();
    expect(s.vm.canSend, isTrue);
    expect(s.thread.timeline.runStatus, 'cancelled');
    expect(s.thread.timeline.events.last.type, 'run.cancelled');
  });

  scenario('another run can finish before the pending creation is rejected', (
    tester,
    s,
  ) async {
    final dispatch = s.reconnectDuringCreate();
    final pendingRequest = s.replayId;
    s.openActive();
    s.history(s.historyId);
    final activeRequest = s.replayId;
    expect(activeRequest, isNot(pendingRequest));
    s.lifecycle('r', 'run.started', commandId: activeRequest);
    s.lifecycle('r', 'run.completed', seq: 2);
    s.receipt(activeRequest);
    expect(s.vm.canSend, isFalse);
    dispatch.complete(false);
    await tester.pump();
    expect(s.vm.activeRunId, isNull);
    expect(s.vm.canSend, isTrue);
    expect(s.snapshot.workspace.threads.single['status'], 'completed');
  });

  scenario('a late dispatch failure preserves an observed run with a gap', (
    tester,
    s,
  ) async {
    final dispatch = s.reconnectDuringCreate();
    final runId = s.vm.activeRunId!;
    final replayId = s.replayId;
    s.delta(null, run: runId, seq: 2);
    dispatch.complete(false);
    await tester.pump();

    expect(s.vm.activeRunId, runId);
    expect(s.vm.canSend, isFalse);
    expect(s.thread.runs[runId]?.phase, RunSyncPhase.replaying);
    s.lifecycle(runId, 'run.started', commandId: replayId);
    s.receipt(replayId, run: runId);
    expect(s.thread.runs[runId]?.cursor, 2);
    expect(s.thread.runs[runId]?.phase, RunSyncPhase.ready);
  });

  scenario('a replay timeout retains the prefix until one explicit retry', (
    tester,
    s,
  ) async {
    s.openActive();
    s.history(s.historyId);
    final expired = s.replayId;
    s.delta(expired);
    s.transport.commands.clear();
    await tester.pump(timeout);
    expect(s.run.phase, RunSyncPhase.failed);
    expect(s.run.errorCode, 'TIMEOUT');
    expect(s.run.cursor, 1);
    expect(s.thread.canRetry, isTrue);
    expect(s.transport.commands, isEmpty);
    s.notifier.retrySync('t');
    s.notifier.retrySync('t');
    expect(s.transport.commands, ['replay:r:2:null']);
    expect(s.replayId, isNot(expired));
    s.delta(expired, seq: 2);
    s.receipt(expired);
    expect(s.run.phase, RunSyncPhase.replaying);
    expect(s.run.cursor, 1);
    s.delta(s.replayId, seq: 2);
    s.receipt(s.replayId, seq: 2);
    expect(s.run.phase, RunSyncPhase.ready);
    expect(s.thread.canRetry, isFalse);
    expect(s.thread.timeline.messages, {'m': '12'});
  });

  scenario('history timeout gates sending and ignores late success', (
    tester,
    s,
  ) async {
    s.notifier.selectThread('t');
    final expired = s.historyId;
    s.transport.commands.clear();
    await tester.pump(timeout);
    expect(s.thread.history, HistoryPageState.failed);
    expect(s.snapshot.canSend, isFalse);
    expect(s.transport.commands, isEmpty);
    s.notifier.retrySync('t');
    s.notifier.retrySync('t');
    expect(s.transport.commands, ['messages:t:null']);
    expect(s.historyId, isNot(expired));
    s.history(expired);
    expect(s.thread.history, HistoryPageState.loading);
    expect(s.snapshot.canSend, isFalse);
    s.history(s.historyId);
    await tester.pump(timeout);
    expect(s.thread.history, HistoryPageState.loaded);
    expect(s.snapshot.canSend, isTrue);
  });

  scenario('a timed out reconnect list is retryable without resending', (
    tester,
    s,
  ) async {
    s.vm.selectThread('t');
    s.history(s.historyId);
    s.transport.connect();
    final expired = s.transport.lastThreadsCommandId!;
    await tester.pump(timeout);
    expect(s.vm.canSend, isFalse);
    expect(s.vm.canRetrySync('t'), isTrue);
    s.transport.commands.clear();
    s.vm.retrySync('t');
    s.vm.retrySync('t');
    expect(s.transport.commands, ['threads']);
    s.control('thread.list_response', {'command_id': expired, 'threads': []});
    expect(s.vm.selectedThreadId, 't');
    expect(s.vm.canSend, isFalse);
    s.control('thread.list_response', {
      'command_id': s.transport.lastThreadsCommandId,
      'threads': [
        {'id': 't'},
      ],
    });
    expect(s.vm.canSend, isFalse);
    s.history(s.historyId);
    expect(s.vm.canSend, isTrue);
    expect(s.vm.canRetrySync('t'), isFalse);
  });

  scenario('only the latest valid reconnect page replaces cached rows', (
    tester,
    s,
  ) async {
    void page(String id, List<Map<String, Object>> rows) => s.control(
      'thread.messages_response',
      {'command_id': id, 'thread_id': 't', 'messages': rows, 'has_more': false},
    );
    void reconnect() {
      s.transport.connect();
      s.control('thread.list_response', {
        'command_id': s.transport.lastThreadsCommandId,
        'threads': [
          {
            'id': 't',
            'latest_run_id': 'r',
            'latest_run_seq': 1,
            'status': 'completed',
          },
        ],
      });
    }

    const row = {
      'thread_id': 't',
      'run_id': 'r',
      'run_seq': 1,
      'id': 'm',
      'created_at': 1,
      'role': 'user',
      'content_json': [
        {'id': 'm', 'role': 'user', 'content': 'saved'},
      ],
    };
    s.vm.selectThread('t');
    page(s.historyId, [row]);
    reconnect();
    final old = s.historyId;
    reconnect();
    final current = s.historyId;
    expect(current, isNot(old));
    page(old, []);
    expect(s.thread.history, HistoryPageState.loading);
    page(current, [
      row,
      {...row, 'id': 'bad', 'content_json': '{'},
    ]);
    expect(s.thread.timeline.messages, {'m': 'saved'});
    expect(s.thread.canRetry, isTrue);
    s.vm.retrySync('t');
    expect(s.transport.commands.last, 'messages:t:null');
    page(current, [row]);
    expect(s.vm.canSend, isFalse);
    page(s.historyId, []);
    expect(s.thread.timeline.messages, isEmpty);
    expect(s.vm.canSend, isTrue);
    await tester.pump(timeout);
    expect(s.thread.canRetry, isFalse);
  });

  scenario('offline deletion retires an existing thread with a pending run', (
    tester,
    s,
  ) async {
    final dispatch = s.reconnectDuringCreate();
    final runId = s.vm.activeRunId!;
    final replay = s.replayId;
    s.control('thread.list_response', {
      'command_id': s.transport.lastThreadsCommandId,
      'threads': [],
    });
    final removed = s.snapshot;
    expect(removed.selectedThreadId, isNull);
    expect(removed.byThread, isEmpty);
    dispatch.complete(false);
    s.missingRun(replay, runId);
    s.lifecycle(runId, 'run.started');
    await tester.pump(timeout);
    expect(s.snapshot, same(removed));
  });

  scenario('confirmed deletion invalidates pending reads and late events', (
    tester,
    s,
  ) async {
    s.openActive();
    final replay = s.replayId;
    final history = s.historyId;
    s.control('thread.deleted', {'thread_id': 't'});
    final removed = s.snapshot;
    s.transport.commands.clear();
    s.history(history);
    s.delta(replay);
    s.receipt(replay);
    s.delta(null);
    await tester.pump(timeout);
    expect(s.snapshot, same(removed));
    expect(s.snapshot.byThread, isEmpty);
    expect(s.snapshot.selectedThreadId, isNull);
    expect(s.transport.commands, isEmpty);
  });

  testWidgets('disposing the projection cancels both reads and subscriptions', (
    tester,
  ) async {
    final s = _Session();
    s.openActive();
    expect(s.thread.history, HistoryPageState.loading);
    expect(s.run.phase, RunSyncPhase.replaying);
    s.container.dispose();
    expect(s.transport.eventCancels, 1);
    expect(s.transport.connectionCancels, 1);
    s.transport.commands.clear();
    s.delta(s.replayId);
    s.transport.changeRunScope();
    expect(s.transport.commands, isEmpty);
    s.transport.dispose();
    // End without advancing the clock so testWidgets detects leaked timers.
  });
}
