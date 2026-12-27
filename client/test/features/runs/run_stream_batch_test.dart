import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/features/runs/run_providers.dart';
import 'package:zora_flutter/features/runs/state/run_scheduling.dart';
import 'package:zora_flutter/features/runs/widgets/trace_builder.dart';

import '../../support/fake_agent_transport.dart';

void main() {
  late FakeAgentTransport transport;
  late ProviderContainer container;
  late List<void Function()> frames;
  late RunProjection actions;
  RunsSnapshot read() => container.read(runProjectionProvider);

  void start([RunCacheBudget budget = const RunCacheBudget()]) {
    transport = FakeAgentTransport();
    frames = [];
    container = ProviderContainer(
      overrides: [
        agentTransportProvider.overrideWithValue(transport),
        runFrameSchedulerProvider.overrideWithValue(frames.add),
        runCacheBudgetProvider.overrideWithValue(budget),
      ],
    );
    actions = container.read(runProjectionProvider.notifier)..start();
    transport.connect();
  }

  setUp(() => start());

  tearDown(() {
    container.dispose();
    transport.dispose();
  });

  void emit(String id, int seq, String type, [Map<String, dynamic>? data]) {
    transport.emit(
      ZoraEvent(
        type: type,
        eventId: '$id-$seq',
        seq: seq,
        threadId: id,
        runId: 'run-$id',
        runSeq: 1,
        createdAt: seq,
        source: 'agent',
        scope: 'local',
        payload: data ?? const {},
      ),
    );
  }

  void delta(String id, int seq) => emit(id, seq, 'message.delta', {
    'role': 'assistant',
    'message_id': 'm',
    'delta': 'x',
  });

  test(
    'a live tail ahead of replay does not force a publish per replay token',
    () {
      emit('a', 1, 'run.started');
      emit('a', 1001, 'run.completed');
      final command = transport.lastReplayCommandId!;
      var updates = 0;
      container.listen(runProjectionProvider, (_, _) => updates++);
      void replay(int seq) {
        transport.emit(
          ZoraEvent(
            type: 'message.delta',
            eventId: 'a-$seq',
            runId: 'run-a',
            seq: seq,
            threadId: 'a',
            runSeq: 1,
            createdAt: seq,
            source: 'agent',
            commandId: command,
            isReplay: true,
            scope: 'local',
            payload: const {
              'role': 'assistant',
              'message_id': 'm',
              'delta': 'x',
            },
          ),
        );
      }

      for (var i = 2; i < 1000; i++) {
        replay(i);
      }
      expect(frames, hasLength(1));
      expect(updates, 0);
      frames.removeAt(0)();
      expect(read().byThread['a']!.runs['run-a']!.cursor, 999);
      expect(read().timelineFor('a').messages['m'], 'x' * 998);
      replay(1000);
      expect(updates, 2);
      expect(read().timelineFor('a').isTerminal, isTrue);
      expect(read().byThread['a']!.latestLiveTerminal!.seq, 1001);
      expect(
        transport.commands.where((x) => x.startsWith('replay:')),
        hasLength(1),
      );
    },
  );

  test(
    'trace follows Runtime pause, resumed status and cancelled approvals',
    () {
      final trace = RunTraceProjector();
      RunTraceSummary current() => trace.project(read().timelineFor('a'));
      emit('a', 1, 'run.started');
      emit('a', 2, 'run.paused');
      expect(current().spans.first.status, TraceSpanStatus.waiting);
      emit('a', 3, 'run.status_changed', {'status': 'running'});
      expect(current().spans.first.status, TraceSpanStatus.running);
      emit('a', 4, 'approval.requested', {'approval_id': 'p'});
      emit('a', 5, 'run.status_changed', {'status': 'waiting_for_approval'});
      expect(current().spans.first.status, TraceSpanStatus.waiting);
      emit('a', 6, 'approval.resolved', {
        'approval_id': 'p',
        'decision': 'cancelled',
      });
      expect(current().spans.last.status, TraceSpanStatus.denied);
    },
  );

  test(
    'one frame publishes a whole burst and keeps older snapshots frozen',
    () {
      emit('a', 1, 'run.started');
      emit('b', 1, 'run.started');
      final before = read();
      var updates = 0;
      container.listen(runProjectionProvider, (_, _) => updates++);
      for (var i = 2; i <= 10001; i++) {
        delta('b', i);
      }
      expect(frames, hasLength(1));
      expect(updates, 0);
      frames.removeAt(0)();
      expect(updates, 1);
      expect(read().byThread['b']!.runs['run-b']!.cursor, 10001);
      expect(read().timelineFor('b').messages['m'], 'x' * 10000);
      expect(read().timelineFor('a'), same(before.timelineFor('a')));
      expect(before.timelineFor('b').events, hasLength(1));
      expect(before.timelineFor('b').messages, isEmpty);
    },
  );

  test(
    'critical events and selection drain the batch without a second publish',
    () {
      emit('a', 1, 'run.started');
      delta('a', 2);
      emit('a', 3, 'approval.requested', {'approval_id': 'approval'});
      expect(read().timelineFor('a').pendingApprovals, contains('approval'));
      expect(read().timelineFor('a').messages['m'], 'x');
      delta('a', 4);
      actions.selectThread(null);
      expect(read().timelineFor('a').messages['m'], 'xx');
      delta('a', 5);
      emit('a', 6, 'run.completed');
      final terminal = read();
      expect(terminal.timelineFor('a').isTerminal, isTrue);
      expect(terminal.timelineFor('a').messages['m'], 'xxx');
      for (final frame in frames) {
        frame();
      }
      expect(read(), same(terminal));
    },
  );

  test(
    'a gap closed by a token still publishes an accepted terminal immediately',
    () {
      emit('a', 1, 'run.started');
      emit('a', 3, 'run.completed');
      delta('a', 2);
      expect(read().timelineFor('a').isTerminal, isTrue);
      expect(read().timelineFor('a').messages['m'], 'x');
    },
  );

  test(
    'scope change discards scheduled work and disposal retires callbacks',
    () {
      emit('a', 1, 'run.started');
      delta('a', 2);
      transport.changeRunScope();
      frames.removeAt(0)();
      expect(read().byThread, isEmpty);
      emit('b', 1, 'run.started');
      delta('b', 2);
      container.dispose();
      frames.removeAt(0)();
      expect(transport.eventCancels, 1);
    },
  );

  test(
    'completed cache uses recency, keeps active turns and reopens cold history',
    () {
      emit('selected', 1, 'run.started');
      emit('selected', 2, 'run.completed');
      emit('active', 1, 'run.started');
      for (var i = 0; i < 100; i++) {
        emit('t$i', 1, 'run.started');
        emit('t$i', 2, 'run.completed');
      }
      final warm = read().byThread;
      expect(warm, hasLength(10));
      expect(warm.keys, containsAll(['selected', 'active', 't99']));
      expect(warm, isNot(contains('t0')));
      expect(read().workspace.threads, hasLength(102));
      actions.selectThread('t0');
      expect(transport.messageCommandIds, contains('t0'));
      expect(read().byThread['t0']!.runs, isEmpty);
      expect(actions.wasThreadRemoved('t0'), isFalse);
    },
  );

  for (final budget in [
    const RunCacheBudget(events: 1),
    const RunCacheBudget(bytes: 1),
  ]) {
    test(
      'soft budget (${budget.events} events, ${budget.bytes} bytes) never evicts an active or pending thread',
      () {
        container.dispose();
        transport.dispose();
        start(budget);
        actions.claimDraft();
        emit('active', 1, 'run.started');
        emit('waiting', 1, 'run.started');
        emit('waiting', 2, 'approval.requested', {'approval_id': 'p'});
        emit('waiting', 3, 'run.completed');
        emit('gap', 2, 'run.completed');
        emit('cold', 1, 'run.started');
        emit('cold', 2, 'run.completed');
        expect(read().byThread.keys, containsAll(['active', 'waiting', 'gap']));
        expect(read().byThread, isNot(contains('cold')));
        expect(
          read().byThread['gap']!.runs['run-gap']!.phase,
          RunSyncPhase.replaying,
        );
        emit('waiting', 4, 'approval.resolved', {'approval_id': 'p'});
        expect(read().byThread, isNot(contains('waiting')));
        emit('active', 2, 'run.completed');
        expect(read().byThread, isNot(contains('active')));
      },
    );
  }

  test('trace snapshots retain old spans and reset when a different run reuses an ID', () {
    final trace = RunTraceProjector();
    emit('a', 1, 'run.started');
    final first = trace.project(read().timelineFor('a'));
    delta('a', 2);
    emit('a', 3, 'tool.requested', {
      'tool_call_id': 't',
      'tool_name': 'file.read',
    });
    emit('a', 4, 'tool.completed', {'tool_call_id': 't'});
    emit('a', 5, 'run.completed');
    final result = trace.project(read().timelineFor('a'));
    expect(result.eventCount, 5);
    expect(result.toolCalls, 1);
    expect(result.spans.last.status, TraceSpanStatus.ok);
    expect(first.spans.single.status, TraceSpanStatus.running);
    transport.changeRunScope();
    emit('a', 1, 'run.started');
    final next = trace.project(read().timelineFor('a'));
    expect(next.eventCount, 1);
    expect(next.toolCalls, 0);
    expect(next.spans.single.status, TraceSpanStatus.running);
  });
}
