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

  void existing() {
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
      'has_more': false,
      'messages': [],
    });
  }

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
    vm.pauseRun('second');
    vm.pauseRun('second');
    final pause = transport.commandIds['run.pause'];
    expect(pause, isNotNull);
    expect(transport.commands.where((c) => c == 'pause:second'), hasLength(1));
    expect(vm.threads.single['status'], 'running');
    emit('run.paused', {}, run: 'second', seq: 2, turn: 2);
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
      seq: 3,
      turn: 2,
    );
    expect(snapshot().isBusy('run.model.set', 'second'), isTrue);
    emit(
      'run.model_changed',
      {'model_id': 'model'},
      run: 'second',
      seq: 4,
      turn: 2,
    );
    expect(snapshot().operations, isEmpty);
    vm.resumeRun('second');
    emit(
      'run.status_changed',
      {'status': 'running'},
      run: 'second',
      seq: 5,
      turn: 2,
    );
    expect(snapshot().operations, isEmpty);
    vm.cancelRun('second');
    emit('run.cancelled', {}, run: 'second', seq: 6, turn: 2);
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
          'content_json': '{"text":"$text"}',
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
