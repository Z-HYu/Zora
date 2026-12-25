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

  _Session() {
    notifier.start();
    transport.connect();
  }

  RunsSnapshot get snapshot => container.read(runProjectionProvider);
  ThreadSnapshot get thread => snapshot.byThread['t']!;
  RunSyncState get run => thread.runs['r']!;
  String get replayId => transport.lastReplayCommandId!;
  String get historyId => transport.lastMessagesCommandId!;

  void openActive() {
    control('thread.list_response', {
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
