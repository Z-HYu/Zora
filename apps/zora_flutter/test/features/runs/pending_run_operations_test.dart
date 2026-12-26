import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/agent_client/agent_transport.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/features/runs/run_providers.dart';
import 'package:zora_flutter/features/runs/state/workspace_models.dart';
import 'package:zora_flutter/features/runs/widgets/run_timeline.dart';
import 'package:zora_flutter/features/runs/widgets/timeline_builder.dart';
import 'package:zora_flutter/theme.dart';
import 'package:zora_flutter/ui/components/components.dart';

import '../../support/fake_agent_transport.dart';

void main() {
  late FakeAgentTransport transport;
  late ProviderContainer container;
  RunsSnapshot snapshot() => container.read(runProjectionProvider);
  setUp(() {
    transport = FakeAgentTransport();
    container = ProviderContainer(
      overrides: [agentTransportProvider.overrideWithValue(transport)],
    );
    container.read(runBindingProvider);
    transport.connect();
  });
  tearDown(() {
    container.dispose();
    transport.dispose();
  });

  void emit(
    String type,
    Map<String, dynamic> data, {
    String? run,
    int seq = 0,
    String thread = 't',
    int turn = 1,
    String? replayId,
  }) {
    transport.emit(
      ZoraEvent(
        eventId: '$type-$run-$seq',
        type: type,
        commandId: replayId,
        isReplay: replayId != null,
        seq: seq,
        runId: run,
        threadId: thread,
        runSeq: seq == 0 ? null : turn,
        createdAt: seq,
        source: 'system',
        scope: 'local',
        payload: data,
      ),
    );
  }

  Map<String, dynamic> saved(String run, int turn) => {
    'id': 'm$turn',
    'thread_id': 't',
    'run_id': run,
    'run_seq': turn,
    'role': 'user',
    'created_at': turn,
    'content_json': [
      {'id': 'm$turn', 'role': 'user', 'content': 'turn $turn'},
    ],
  };

  void existing({bool withHistory = false, bool hasMore = false}) {
    emit('thread.list_response', {
      'command_id': transport.lastThreadsCommandId,
      'threads': [
        {
          'id': 't',
          'latest_run_id': 'first',
          'latest_run_seq': 1,
          'status': 'completed',
          'title': 'Previous title',
        },
      ],
    });
    container.read(runProjectionProvider.notifier).selectThread('t');
    emit('thread.messages_response', {
      'command_id': transport.lastMessagesCommandId,
      'thread_id': 't',
      'has_more': hasMore,
      if (hasMore) 'next_before_id': 'm1',
      'messages': [if (withHistory) saved('first', 1)],
    });
  }

  test('deleting the selection leaves a draft that live runs cannot claim', () {
    existing();
    final vm = container.read(runBindingProvider).viewModel;
    transport.connect();
    emit('thread.list_response', {
      'command_id': transport.lastThreadsCommandId,
      'threads': [],
    });
    expect(vm.selectedThreadId, isNull);
    emit('run.started', {}, thread: 'b', run: 'other', seq: 1);
    emit('run.completed', {}, thread: 'b', run: 'other', seq: 2);
    expect(vm.selectedThreadId, isNull);
    vm.createRun('draft');
    expect(transport.lastCreate!['threadId'], isNot(anyOf('t', 'b')));
  });

  test(
    'a correlated deleted-thread rejection retires the stale send target',
    () {
      existing();
      final vm = container.read(runBindingProvider).viewModel;
      vm.createRun('stale');
      final op = snapshot().operations.values.single;
      void reject(String command) => emit('error', {
        'command_id': command,
        'command_type': 'run.create',
        'thread_id': 't',
        'run_id': op.runId,
        'code': 'THREAD_DELETED',
      });
      reject('unrelated');
      expect(vm.selectedThreadId, 't');
      reject(op.commandId);
      expect(vm.selectedThreadId, isNull);
      expect(vm.threads, isEmpty);
      expect(snapshot().operations, isEmpty);
      expect(snapshot().byThread, isNot(contains('t')));
      emit('run.started', {}, run: 'late', seq: 1, turn: 2);
      expect(vm.threads, isEmpty);
      expect(vm.canSend, isTrue);
    },
  );

  void listThirdRun() {
    emit('thread.list_response', {
      'command_id': transport.lastThreadsCommandId,
      'threads': [
        {
          'id': 't',
          'latest_run_id': 'third',
          'active_run_id': 'third',
          'latest_run_seq': 3,
          'latest_event_seq': 3,
          'status': 'paused',
        },
      ],
    });
  }

  test('a new live turn after the history request survives replacement', () {
    existing(withHistory: true);
    transport.connect();
    emit('thread.list_response', {
      'command_id': transport.lastThreadsCommandId,
      'threads': [
        {
          'id': 't',
          'latest_run_id': 'first',
          'latest_run_seq': 1,
          'status': 'completed',
        },
      ],
    });
    final page = transport.lastMessagesCommandId;
    emit('run.started', {}, run: 'new', seq: 1, turn: 2);
    emit(
      'message.delta',
      {'message_id': 'm2', 'role': 'user', 'delta': 'new input'},
      run: 'new',
      seq: 2,
      turn: 2,
    );
    emit('run.completed', {}, run: 'new', seq: 3, turn: 2);
    emit('thread.messages_response', {
      'command_id': page,
      'thread_id': 't',
      'has_more': false,
      'messages': [saved('first', 1)],
    });
    final thread = snapshot().byThread['t']!;
    expect(thread.timeline.messages.values, ['turn 1', 'new input']);
    expect(thread.runs['new']?.cursor, 3);
    expect(thread.canSend, isTrue);
  });

  test('reconnect retries a failed turn with the saved input only', () {
    existing();
    final vm = container.read(runBindingProvider).viewModel;
    emit('run.started', {}, run: 'failed', turn: 2, seq: 1);
    emit(
      'message.delta',
      {'message_id': 'm2', 'role': 'user', 'delta': 'turn 2'},
      run: 'failed',
      turn: 2,
      seq: 2,
    );
    emit('run.failed', {'error': 'failure'}, run: 'failed', turn: 2, seq: 3);
    transport.connect();
    emit('thread.list_response', {
      'command_id': transport.lastThreadsCommandId,
      'threads': [
        {
          'id': 't',
          'latest_run_id': 'failed',
          'latest_run_seq': 2,
          'status': 'failed',
        },
      ],
    });
    emit('thread.messages_response', {
      'command_id': transport.lastMessagesCommandId,
      'thread_id': 't',
      'has_more': false,
      'messages': [saved('failed', 2)],
    });
    final items = buildTimelineItems(vm.timelineFor('t'));
    final input = items.whereType<TimelineUserMessage>().single;
    expect(
      items.whereType<TimelineMetaFailed>().single.retryMessage?.messageId,
      input.messageId,
    );
    expect(vm.canRetryTurn('t', input), isTrue);
    expect(transport.lastCreate, isNull);
  });

  void replayTurn(String request, String run, int turn, String last) {
    void event(
      int seq,
      String type, [
      Map<String, dynamic> payload = const {},
    ]) =>
        emit(type, payload, run: run, seq: seq, turn: turn, replayId: request);
    event(1, 'run.started');
    event(2, 'message.delta', {
      'role': 'user',
      'message_id': 'm$turn',
      'delta': 'turn $turn',
    });
    event(3, last);
    emit('events.replay_response', {
      'command_id': request,
      'run_id': run,
      'ok': true,
      'from_seq': 1,
      'through_seq': 3,
      'high_watermark': 3,
      'last_returned_seq': 3,
      'next_from_seq': 4,
      'returned_count': 3,
      'has_more': false,
    });
  }

  void refreshTurns(String second) {
    emit('thread.messages_response', {
      'command_id': transport.lastMessagesCommandId,
      'thread_id': 't',
      'has_more': false,
      'messages': [saved('first', 1), saved(second, 2), saved('third', 3)],
    });
  }

  for (final liveFirst in [false, true]) {
    test(
      'reconnect fills the gap before a paused run, live first=$liveFirst',
      () {
        existing(withHistory: true);
        final vm = container.read(runBindingProvider).viewModel;
        final old = transport.lastMessagesCommandId;
        transport.connect();
        if (liveFirst) {
          emit('run.started', {}, run: 'third', seq: 1, turn: 3);
          emit(
            'message.delta',
            {'role': 'user', 'message_id': 'm3', 'delta': 'turn 3'},
            run: 'third',
            seq: 2,
            turn: 3,
          );
          emit('run.paused', {}, run: 'third', seq: 3, turn: 3);
        }
        listThirdRun();
        expect(transport.lastMessagesCommandId, isNot(old));
        if (!liveFirst) {
          replayTurn(transport.lastReplayCommandId!, 'third', 3, 'run.paused');
        }
        refreshTurns('second');
        expect(vm.timelineFor('t').messages.values, [
          'turn 1',
          'turn 2',
          'turn 3',
        ]);
        expect(vm.timelineFor('t').runStatus, 'paused');
        expect(vm.confirmedActiveRunId, 'third');
        expect(vm.canSend, isFalse);
      },
    );
  }

  test(
    'reconnect fills newer turns even when an older page was interrupted',
    () {
      existing(withHistory: true, hasMore: true);
      final vm = container.read(runBindingProvider).viewModel;
      vm.loadOlderMessages('t');
      expect(transport.commands.last, 'messages:t:m1');
      final older = transport.lastMessagesCommandId;
      transport.connect();
      listThirdRun();
      expect(transport.lastMessagesCommandId, isNot(older));
      expect(
        transport.commands.where((c) => c.startsWith('messages:')).last,
        'messages:t:null',
      );
      emit('thread.messages_response', {
        'command_id': transport.lastMessagesCommandId,
        'thread_id': 't',
        'has_more': true,
        'next_before_id': 'm1',
        'messages': [saved('first', 1), saved('second', 2), saved('third', 3)],
      });
      expect(vm.timelineFor('t').messages['m2'], 'turn 2');
      vm.loadOlderMessages('t');
      expect(transport.commands.last, 'messages:t:m1');
    },
  );

  for (final localFirst in [false, true]) {
    test(
      'reconnect follows both pending and confirmed runs, local first=$localFirst',
      () {
        existing(withHistory: true);
        final vm = container.read(runBindingProvider).viewModel;
        vm.createRun('turn 2');
        final local = vm.activeRunId!;
        transport.connect();
        final pending = transport.lastReplayCommandId!;
        listThirdRun();
        final current = transport.lastReplayCommandId!;
        expect(transport.commands.where((c) => c.startsWith('replay:')), [
          'replay:$local:1:null',
          'replay:third:1:null',
        ]);
        void confirm() => replayTurn(pending, local, 2, 'run.completed');
        if (localFirst) confirm();
        replayTurn(current, 'third', 3, 'run.paused');
        refreshTurns(local);
        if (!localFirst) confirm();
        final thread = snapshot().byThread['t']!;
        expect(thread.runs[local]?.phase, RunSyncPhase.ready);
        expect(thread.runs['third']?.phase, RunSyncPhase.ready);
        expect(thread.timeline.messages.values, ['turn 1', 'turn 2', 'turn 3']);
        expect(thread.timeline.pendingTurn, isNull);
        expect(thread.timeline.runStatus, 'paused');
        expect(vm.confirmedActiveRunId, 'third');
        expect(
          transport.commands.where((c) => c.startsWith('create:')),
          hasLength(1),
        );
      },
    );
  }

  test(
    'a local first send has no remote deletion target while dispatching',
    () async {
      final vm = container.read(runBindingProvider).viewModel;
      final dispatch = Completer<bool>();
      transport.createRunResult = dispatch.future;
      vm.createRun('first');
      final id = vm.selectedThreadId!;
      vm.deleteThread(id);
      expect(transport.commandIds['thread.delete'], isNull);
      expect(vm.selectedThreadId, id);
      dispatch.complete(false);
      await Future<void>.delayed(Duration.zero);
      vm.deleteThread(id);
      expect(vm.selectedThreadId, isNull);
      expect(vm.threads, isEmpty);
      expect(snapshot().operations, isEmpty);
      expect(transport.commandIds['thread.delete'], isNull);
    },
  );

  test('typed summaries keep unknown statuses and normalize model flags', () {
    const future = RunSummary({'status': 'future', 'active_run_id': 5});
    expect(future.status, RunStatus.unknown);
    expect(future.status.isTerminal, isFalse);
    expect(future.activeRunId, isNull);
    expect(const ModelConfig({'isActive': 1}).isActive, isTrue);
    expect(const ModelConfig({'isActive': true}).isActive, isTrue);
    expect(const ModelConfig({'isActive': 0}).isActive, isFalse);
    expect(const ApprovalSummary({'run_id': ''}).runId, isNull);
  });

  test(
    'a failed dispatch cannot rewrite a previous terminal execution',
    () async {
      existing();
      final vm = container.read(runBindingProvider).viewModel;
      transport.createRunResult = false;
      vm.createRun('same text');
      expect(vm.canSend, isFalse);
      await Future<void>.delayed(Duration.zero);
      expect(vm.threads.single['status'], 'completed');
      expect(vm.threads.single['latest_run_id'], 'first');
      expect(vm.timelineFor('t').events, isEmpty);
      expect(vm.timelineFor('t').messages, isEmpty);
      final bubble = buildTimelineItems(vm.timelineFor('t'))
          .whereType<TimelineUserMessage>()
          .single;
      expect(bubble.text, 'same text');
      expect(vm.canRetryTurn('t', bubble), isTrue);
      expect(snapshot().canSend, isTrue);
    },
  );

  test('identical retries ignore the previous command and replace only their own echo', () async {
    existing();
    final vm = container.read(runBindingProvider).viewModel;
    final selection = {'mode': 'explicit', 'skill_id': 'abc'};
    vm.createSkillRun(
      'same',
      skillSelection: selection,
      privacyMode: 'local_only',
    );
    selection['skill_id'] = 'modified';
    final first = snapshot().operations.values.single;
    expect(transport.commandIds['run.create'], first.commandId);
    expect(first.turn?.skillSelection?['skill_id'], 'abc');
    expect(() => first.turn?.skillSelection?.clear(), throwsUnsupportedError);
    await Future<void>.delayed(Duration.zero);
    expect(
      snapshot().operations.values.single.phase,
      OperationPhase.awaitingAck,
    );
    emit('error', {
      'command_id': first.commandId,
      'command_type': 'run.create',
      'message': 'Rejected by policy',
    });
    final previous = vm.timelineFor('t');
    expect(previous.pendingTurn?.phase, OperationPhase.rejected);
    expect(previous.events, isEmpty);
    final bubble = buildTimelineItems(previous)
        .whereType<TimelineUserMessage>()
        .single;
    vm.retryTurn('t', bubble);
    vm.retryTurn('t', bubble);
    final second = snapshot().operations.values.single;
    expect(second.commandId, isNot(first.commandId));
    expect(second.runId, isNot(first.runId));
    expect(
      transport.lastCreate?['skillSelection'],
      containsPair('skill_id', 'abc'),
    );
    expect(transport.lastCreate?['privacyMode'], 'local_only');
    expect(transport.commands.where((c) => c == 'create:same'), hasLength(2));
    emit('command.ack', {
      'command_id': first.commandId,
      'command_type': 'run.create',
    });
    emit('error', {
      'command_id': first.commandId,
      'command_type': 'run.create',
      'run_id': second.runId,
    });
    expect(snapshot().operations.values.single, same(second));
    emit('command.ack', {
      'command_id': second.commandId,
      'command_type': 'run.create',
    });
    await Future<void>.delayed(Duration.zero);
    expect(snapshot().operations.values.single.phase, OperationPhase.accepted);
    expect(vm.confirmedActiveRunId, isNull);
    emit(
      'message.delta',
      {'message_id': 'old', 'role': 'user', 'delta': 'same'},
      run: 'first',
      seq: 1,
    );
    expect(vm.timelineFor('t').pendingTurn?.commandId, second.commandId);
    List<TimelineUserMessage> users() =>
        buildTimelineItems(vm.timelineFor('t'))
            .whereType<TimelineUserMessage>()
            .toList();
    expect(users(), hasLength(2));
    final key = users().last.stableId;
    emit('run.started', {}, run: second.runId, seq: 1, turn: 2);
    expect(vm.confirmedActiveRunId, second.runId);
    emit(
      'message.started',
      {'message_id': 'new', 'role': 'user'},
      run: second.runId,
      seq: 2,
      turn: 2,
    );
    expect(users().last.text, 'same');
    emit(
      'message.delta',
      {'message_id': 'new', 'role': 'user', 'delta': 'same'},
      run: second.runId,
      seq: 3,
      turn: 2,
    );
    expect(users().map((m) => m.messageId), ['old', 'new']);
    expect(users().last.stableId, key);
    expect(snapshot().operations, isEmpty);
    expect(previous.pendingTurn?.phase, OperationPhase.rejected);
  });

  testWidgets(
    'ack timeout issues reads only and a late receipt cannot retry a write',
    (tester) async {
      final vm = container.read(runBindingProvider).viewModel;
      vm.createRun('once');
      final op = snapshot().operations.values.single;
      await tester.pump(const Duration(seconds: 31));
      expect(snapshot().operations.values.single.phase, OperationPhase.unknown);
      expect(vm.canSend, isFalse);
      expect(transport.commands, contains('replay:${op.runId}:1:null'));
      emit('command.ack', {
        'command_id': op.commandId,
        'command_type': 'run.create',
      }, thread: op.threadId);
      vm.createRun('once');
      expect(transport.commands.where((c) => c == 'create:once'), hasLength(1));
      emit('events.replay_response', {
        'command_id': transport.lastReplayCommandId,
        'run_id': op.runId,
        'ok': false,
        'error': {'code': 'RUN_NOT_FOUND'},
      });
      expect(vm.canSend, isTrue);
      expect(
        snapshot().operations.values.single.phase,
        OperationPhase.rejected,
      );
      expect(vm.threads.single['status'], 'rejected');
      expect(vm.timelineFor(op.threadId).events, isEmpty);
    },
  );

  test(
    'disconnect after acceptance and a scope change retire all pending work',
    () async {
      existing();
      final vm = container.read(runBindingProvider).viewModel;
      final sending = Completer<bool>();
      transport.createRunResult = sending.future;
      vm.createRun('once');
      final old = snapshot().operations.values.single;
      emit('command.ack', {
        'command_type': 'run.create',
        'command_id': old.commandId,
      });
      transport.transition(ConnectionPhase.disconnected);
      expect(snapshot().operations.values.single.phase, OperationPhase.unknown);
      transport.connect();
      expect(transport.commands.where((c) => c == 'create:once'), hasLength(1));
      transport.changeRunScope();
      sending.complete(false);
      await Future<void>.delayed(Duration.zero);
      expect(snapshot().operations, isEmpty);
      expect(snapshot().workspace.threads, isEmpty);
      expect(snapshot().byThread, isEmpty);
    },
  );

  test('control confirmations beat late errors and stale thread summaries', () {
    existing();
    final vm = container.read(runBindingProvider).viewModel;
    emit('run.started', {}, run: 'second', turn: 2, seq: 1);
    emit(
      'message.delta',
      {'role': 'user', 'message_id': 'm2', 'delta': 'turn 2'},
      run: 'second',
      seq: 2,
      turn: 2,
    );
    vm.pauseRun('second');
    vm.pauseRun('second');
    final pause = transport.commandIds['run.pause'];
    expect(pause, isNotNull);
    expect(transport.commands.where((c) => c == 'pause:second'), hasLength(1));
    expect(vm.threads.single['status'], 'running');
    emit('run.paused', {}, run: 'second', seq: 3, turn: 2);
    emit('error', {'command_type': 'run.pause', 'command_id': pause});
    expect(snapshot().operations, isEmpty);
    emit('thread.list_response', {
      'command_id': transport.lastThreadsCommandId,
      'threads': [
        {
          'id': 't',
          'latest_run_id': 'second',
          'active_run_id': 'second',
          'latest_run_seq': 2,
          'latest_event_seq': 1,
          'status': 'running',
        },
      ],
    });
    expect(vm.threads.single['status'], 'paused');
    expect(vm.timelineFor('t').runStatus, 'paused');
    vm.setRunModel('second', 'model');
    emit(
      'run.model_changed',
      {'model_id': 'other'},
      run: 'second',
      seq: 4,
      turn: 2,
    );
    expect(snapshot().isBusy('run.model.set', 'second'), isTrue);
    emit(
      'run.model_changed',
      {'model_id': 'model'},
      run: 'second',
      seq: 5,
      turn: 2,
    );
    expect(snapshot().operations, isEmpty);
    vm.resumeRun('second');
    emit(
      'run.status_changed',
      {'status': 'running'},
      run: 'second',
      seq: 6,
      turn: 2,
    );
    expect(snapshot().operations, isEmpty);
    vm.cancelRun('second');
    emit('run.cancelled', {}, run: 'second', seq: 7, turn: 2);
    expect(vm.canSend, isTrue);
    expect(snapshot().operations, isEmpty);
  });

  test('an expired approval cannot reappear from a pre-decision list', () {
    existing();
    final vm = container.read(runBindingProvider).viewModel;
    emit('run.started', {}, run: 'second', turn: 2, seq: 1);
    emit(
      'approval.requested',
      {'approval_id': 'a', 'tool_call_id': 'tool'},
      run: 'second',
      turn: 2,
      seq: 2,
    );
    final request = transport.lastApprovalsCommandId;
    vm.resolveApproval('a', 'approved');
    vm.resolveApproval('a', 'denied');
    expect(snapshot().isBusy('approval.resolve', 'a'), isTrue);
    emit(
      'approval.expired',
      {'approval_id': 'a'},
      run: 'second',
      turn: 2,
      seq: 3,
    );
    emit('approval.list_response', {
      'command_id': request,
      'approvals': [
        {
          'id': 'a',
          'run_id': 'second',
          'thread_id': 't',
          'tool_call_id': 'tool',
        },
      ],
    });
    vm.resolveApproval('a', 'approved');
    expect(
      transport.commands.where((c) => c.startsWith('approval:')),
      hasLength(1),
    );
    expect(snapshot().operations, isEmpty);
    expect(vm.approvals, isEmpty);
    expect(vm.timelineFor('t').pendingApprovals, isEmpty);
  });

  test(
    'delete rejection preserves history and a later confirmed deletion wins',
    () {
      existing();
      final vm = container.read(runBindingProvider).viewModel;
      vm.deleteThread('t');
      expect(vm.canSend, isFalse);
      final first = transport.commandIds['thread.delete'];
      emit('error', {
        'command_type': 'thread.delete',
        'command_id': first,
        'message': 'Cannot delete',
      });
      expect(vm.canSend, isTrue);
      expect(vm.selectedThreadId, 't');
      vm.deleteThread('t');
      emit('error', {'command_type': 'thread.delete', 'command_id': first});
      expect(snapshot().isBusy('thread.delete', 't'), isTrue);
      emit('thread.deleted', {'thread_id': 't'});
      expect(vm.selectedThreadId, isNull);
      expect(snapshot().operations, isEmpty);
      expect(vm.threads, isEmpty);
    },
  );

  void newest(String run, String text) {
    emit('thread.messages_response', {
      'command_id': transport.lastMessagesCommandId,
      'thread_id': 't',
      'has_more': false,
      'messages': [
        {
          'id': 'persisted',
          'run_id': run,
          'thread_id': 't',
          'run_seq': 2,
          'role': 'user',
          'created_at': 1,
          'content_json': [
            {'id': 'persisted', 'role': 'user', 'content': text},
          ],
        },
      ],
    });
  }

  test(
    'an idle cached conversation receives the turn completed on another device',
    () {
      existing();
      final vm = container.read(runBindingProvider).viewModel;
      final previous = transport.lastMessagesCommandId;
      transport.transition(ConnectionPhase.disconnected);
      transport.connect();
      emit('thread.list_response', {
        'command_id': transport.lastThreadsCommandId,
        'threads': [
          {
            'id': 't',
            'latest_run_id': 'phone',
            'latest_run_seq': 2,
            'latest_event_seq': 8,
            'status': 'completed',
          },
        ],
      });
      expect(vm.canSend, isFalse);
      expect(transport.lastMessagesCommandId, isNot(previous));
      newest('phone', 'from phone');
      expect(vm.timelineFor('t').messages['persisted'], 'from phone');
      expect(vm.canSend, isTrue);
    },
  );

  test('an interrupted remote turn recovers input committed before its first delta', () {
    existing(withHistory: true);
    final vm = container.read(runBindingProvider).viewModel;
    emit('run.started', {}, run: 'remote', seq: 1, turn: 2);
    final previous = transport.lastMessagesCommandId;
    transport.connect();
    final replay = transport.lastReplayCommandId;
    emit('thread.list_response', {
      'command_id': transport.lastThreadsCommandId,
      'threads': [
        {
          'id': 't',
          'latest_run_id': 'remote',
          'latest_run_seq': 2,
          'latest_event_seq': 2,
          'status': 'cancelled',
        },
      ],
    });
    emit(
      'run.cancelled',
      {'reason': 'interrupted'},
      run: 'remote',
      seq: 2,
      turn: 2,
      replayId: replay,
    );
    emit('events.replay_response', {
      'command_id': replay,
      'run_id': 'remote',
      'ok': true,
      'from_seq': 2,
      'through_seq': 2,
      'high_watermark': 2,
      'last_returned_seq': 2,
      'next_from_seq': 3,
      'returned_count': 1,
      'has_more': false,
    });
    expect(transport.lastMessagesCommandId, isNot(previous));
    newest('remote', 'committed input');
    expect(vm.timelineFor('t').messages.values, ['committed input']);
    expect(
      buildTimelineItems(vm.timelineFor('t'))
          .whereType<TimelineMetaCancelled>(),
      hasLength(1),
    );
    expect(vm.canSend, isTrue);
  });

  test(
    'stop immediately after start recovers saved input without a user delta',
    () {
      existing();
      final vm = container.read(runBindingProvider).viewModel;
      vm.createRun('stop now');
      final run = vm.activeRunId!;
      emit('run.started', {}, run: run, seq: 1, turn: 2);
      vm.cancelRun(run);
      final previous = transport.lastMessagesCommandId;
      emit('run.cancelled', {}, run: run, seq: 2, turn: 2);
      expect(transport.lastMessagesCommandId, isNot(previous));
      expect(vm.canSend, isFalse);
      expect(
        buildTimelineItems(vm.timelineFor('t'))
            .whereType<TimelineUserMessage>()
            .single
            .text,
        'stop now',
      );
      newest(run, 'stop now');
      final items = buildTimelineItems(vm.timelineFor('t'));
      expect(
        items.whereType<TimelineUserMessage>().single.messageId,
        'persisted',
      );
      expect(
        items.whereType<TimelineMetaCancelled>().single.retryMessage?.text,
        'stop now',
      );
      expect(vm.timelineFor('t').pendingTurn, isNull);
      expect(vm.canSend, isTrue);
    },
  );

  test('choosing a new conversation keeps focus when the previous start arrives late', () {
    existing();
    final vm = container.read(runBindingProvider).viewModel;
    vm.createRun('old thread');
    final run = vm.activeRunId!;
    vm.selectThread(null);
    emit('run.started', {}, run: run, seq: 1, turn: 2);
    expect(vm.selectedThreadId, isNull);
    expect(vm.canSend, isTrue);
  });
  test(
    'a historical pause cannot acknowledge a new pause during initial replay',
    () {
      final vm = container.read(runBindingProvider).viewModel;
      emit('thread.list_response', {
        'command_id': transport.lastThreadsCommandId,
        'threads': [
          {
            'id': 't',
            'active_run_id': 'r',
            'latest_run_id': 'r',
            'latest_run_seq': 1,
            'latest_event_seq': 3,
            'status': 'running',
          },
        ],
      });
      vm.selectThread('t');
      final page = transport.lastReplayCommandId!;
      vm.pauseRun('r');
      emit('run.started', {}, run: 'r', seq: 1, replayId: page);
      emit('run.paused', {}, run: 'r', seq: 2, replayId: page);
      expect(snapshot().isBusy('run.pause', 'r'), isTrue);
      expect(vm.timelineFor('t').runStatus, 'running');
      expect(
        buildTimelineItems(vm.timelineFor('t')).whereType<TimelineRunPaused>(),
        isEmpty,
      );
      emit(
        'run.status_changed',
        {'status': 'running'},
        run: 'r',
        seq: 3,
        replayId: page,
      );
      emit('error', {
        'command_id': transport.commandIds['run.pause'],
        'command_type': 'run.pause',
        'message': 'Tool in progress',
      });
      expect(snapshot().operations.values.single.message, 'Tool in progress');
    },
  );

  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: ShadApp(
          theme: ZoraTheme.lightTheme,
          home: Scaffold(
            body: RunTimeline.connected(
              filterThreadId: 't',
              viewModel: container.read(runBindingProvider).viewModel,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets(
    'the failed echo offers one explicit retry and keeps its key on confirmation',
    (tester) async {
      existing();
      final vm = container.read(runBindingProvider).viewModel;
      transport.createRunResult = false;
      vm.createRun('only once');
      await tester.pump();
      await mount(tester);
      expect(find.text('未能发送，请检查连接。'), findsOneWidget);
      expect(find.byTooltip('重试'), findsOneWidget);
      transport.createRunResult = true;
      await tester.tap(find.byTooltip('重试'));
      await tester.pump();
      final run = vm.activeRunId!;
      final key = find.byKey(ValueKey('user_$run'));
      expect(key, findsOneWidget);
      final original = tester.element(key);
      emit('run.started', {}, run: run, seq: 1, turn: 2);
      emit(
        'message.delta',
        {'role': 'user', 'message_id': 'actual', 'delta': 'only once'},
        run: run,
        seq: 2,
        turn: 2,
      );
      await tester.pump();
      expect(tester.element(key), same(original));
      expect(find.byTooltip('重试'), findsNothing);
      expect(
        transport.commands.where((c) => c == 'create:only once'),
        hasLength(2),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
  );

  testWidgets(
    'inline approvals follow the pending decision from the workspace',
    (tester) async {
      existing();
      final vm = container.read(runBindingProvider).viewModel;
      emit('run.started', {}, run: 'r', seq: 1, turn: 2);
      emit(
        'approval.requested',
        {'approval_id': 'approve', 'tool_call_id': 'call'},
        run: 'r',
        seq: 2,
        turn: 2,
      );
      await mount(tester);
      ZoraButton button() =>
          tester.widget<ZoraButton>(find.widgetWithText(ZoraButton, '批准执行'));
      expect(button().onPressed, isNotNull);
      vm.resolveApproval('approve', 'approved');
      emit('error', {
        'command_id': transport.commandIds['approval.resolve'],
        'command_type': 'approval.resolve',
        'approval_id': 'approve',
        'tool_call_id': 'other',
      });
      await tester.pump();
      expect(button().onPressed, isNull);
      emit('error', {
        'command_type': 'approval.resolve',
        'command_id': transport.commandIds['approval.resolve'],
        'message': 'denied',
      });
      await tester.pump();
      expect(button().onPressed, isNotNull);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
  );
}
