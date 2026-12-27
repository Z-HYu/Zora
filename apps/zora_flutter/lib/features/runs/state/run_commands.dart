part of 'run_projection.dart';

/// Explicit effects share the projection's scope, single subscription and
/// publication boundary. Only a fresh user action can dispatch a write.
extension RunCommands on RunProjection {
  /// Reserves a fresh execution before signing or sending. [echo] contains
  /// display metadata only and never enters the persisted event stream.
  void submit(
    String text, {
    required String? threadId,
    required String? modelId,
    required List<Map<String, dynamic>>? input,
    required Map<String, dynamic>? skillSelection,
    required String privacyMode,
    required Map<String, dynamic> echo,
  }) {
    if (!_coordinator.isCurrent ||
        !_repository.isConnected ||
        !snapshot.canSend ||
        (threadId != null && threadId != _selected)) {
      return;
    }
    final isNew = _selected == null;
    final id = _selected ?? RunProjection._uuid.v4();
    final run = RunProjection._uuid.v4();
    final op = RunOperation(
      commandId: RunProjection._uuid.v4(),
      commandType: 'run.create',
      threadId: id,
      runId: run,
      turn: (
        text: text,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        modelId: modelId,
        privacyMode: privacyMode,
        skillSelection: skillSelection == null
            ? null
            : freezeRow(skillSelection),
        echo: freezeRow(echo),
      ),
    );
    if (!_commands.begin(op)) return;
    _selected = id;
    _draftModel = null;
    _runRows = const [];
    _coordinator.refreshTurn(id, newThread: isNew);
    _dispatch(
      op,
      () => _repository.createRun(
        text,
        threadId: id,
        runId: run,
        commandId: op.commandId,
        input: input,
        skillSelection: skillSelection,
        privacyMode: privacyMode,
        modelId: modelId,
      ),
    );
  }

  /// Leave the timeline in place until a deletion event or a subsequent
  /// authorized list confirms removal. An unsent draft has no remote owner.
  void deleteThread(String id) {
    final draft = _commands.turnFor(id);
    if (_thread(id) == null && draft != null && draft.failed) {
      _forgetThread(id);
      _publish();
      return;
    }
    _action(
      'thread.delete',
      id,
      (command) => _repository.deleteThread(id, commandId: command),
    );
  }

  /// Confirm a requested title through the thread event or a list refresh.
  void renameThread(String id, String title) => _action(
    'thread.rename',
    id,
    (command) => _repository.renameThread(id, title, commandId: command),
    value: title,
  );

  /// Target the selected confirmed execution even if an old widget callback
  /// fires after a selection change.
  void controlRun(String type, String runId, {String? modelId}) {
    final thread = _selected;
    if (thread == null || RunSummary(_thread(thread)).activeRunId != runId) {
      return;
    }
    _action(
      type,
      thread,
      (command) => switch (type) {
        'run.pause' => _repository.pauseRun(runId, commandId: command),
        'run.resume' => _repository.resumeRun(runId, commandId: command),
        'run.cancel' => _repository.cancelRun(runId, commandId: command),
        'run.model.set' => _repository.setRunModel(
          runId,
          modelId!,
          commandId: command,
        ),
        _ => throw ArgumentError.value(type),
      },
      runId: runId,
      value: modelId,
    );
  }

  /// Both approval surfaces resolve the original request, never the current
  /// selection's active execution. Expired requests cannot be resurrected.
  void resolveApproval(String approvalId, String decision) {
    if (_settledApprovals.contains(approvalId)) return;
    final row = ApprovalSummary(
      _workspace.approvals
          .where((item) => item['id'] == approvalId)
          .firstOrNull,
    );
    final event =
        snapshot.byThread[_selected]?.timeline.pendingApprovals[approvalId];
    final thread = event?.threadId ?? row.threadId;
    final run = event?.runId ?? row.runId;
    final tool = event?.payload['tool_call_id'] ?? row.toolCallId;
    if (thread == null || run == null || tool is! String) return;
    _action(
      'approval.resolve',
      thread,
      (command) => _repository.resolveApproval(
        approvalId,
        decision,
        runId: run,
        toolCallId: tool,
        commandId: command,
      ),
      runId: run,
      approvalId: approvalId,
      toolCallId: tool,
    );
  }

  void _action(
    String type,
    String thread,
    Future<bool> Function(String) send, {
    String? runId,
    String? approvalId,
    String? toolCallId,
    String? value,
  }) {
    if (!_coordinator.isCurrent || _coordinator.isRemoved(thread)) return;
    if ((type == 'thread.delete' || type == 'thread.rename') &&
        snapshot.byThread[thread]?.awaitingCreation == true) {
      return;
    }
    final row = RunSummary(_thread(thread));
    final listed = row.latestRunId == runId ? row.eventSeq : null;
    final cursor = snapshot.byThread[thread]?.runs[runId]?.cursor ?? 0;
    final op = RunOperation(
      commandId: RunProjection._uuid.v4(),
      commandType: type,
      afterSeq: listed != null && listed > cursor ? listed : cursor,
      threadId: thread,
      runId: runId,
      approvalId: approvalId,
      toolCallId: toolCallId,
      value: value,
    );
    if (_commands.begin(op)) _dispatch(op, () => send(op.commandId));
  }

  void _dispatch(RunOperation op, Future<bool> Function() send) {
    _publish();
    unawaited(() async {
      bool sent;
      try {
        sent = await send();
      } catch (_) {
        sent = false;
      }
      // A synchronous event may already have confirmed the effect. An old
      // completion must also be harmless across retry, deletion and disposal.
      final current = _commands.snapshot[op.commandId];
      if (current == null ||
          !current.busy ||
          !_coordinator.isCurrent ||
          current.phase == OperationPhase.accepted) {
        return;
      }
      if (!sent) {
        if (!_failCommand(
          current,
          OperationPhase.dispatchFailed,
          'run.dispatch_failed',
        )) {
          return;
        }
      } else if (current.phase == OperationPhase.submitting) {
        _transition(current, OperationPhase.awaitingAck);
      } else {
        return;
      }
      _publish();
    }());
  }

  void _transition(RunOperation op, OperationPhase phase, [String? reason]) {
    _commands.update(op, phase, reason);
    if (op.turn != null) _coordinator.refreshTurn(op.threadId);
  }

  bool _failCommand(RunOperation op, OperationPhase phase, String reason) {
    if (op.turn != null) {
      if (!_coordinator.discardUnseenRun(op.threadId, op.runId!)) return false;
      final active = _thread(op.threadId)?['active_run_id'];
      if (active is String && active != op.runId) {
        _coordinator.replayUnseen(op.threadId, active);
      }
    }
    _transition(op, phase, reason);
    return true;
  }

  bool _missingRun(String thread, String run) {
    final op = _commands.turnFor(thread);
    return op != null &&
        op.busy &&
        op.runId == run &&
        _failCommand(op, OperationPhase.rejected, 'run.not_created');
  }

  bool _receipt(ZoraEvent event) {
    final op = _commands.match(event);
    if (op == null) return false;
    final payload = event.payload as Map;
    if (event.type == 'command.ack') {
      if (op.phase == OperationPhase.accepted ||
          op.phase == OperationPhase.unknown) {
        return false;
      }
      _transition(op, OperationPhase.accepted);
      return true;
    }
    if (payload['code'] == 'COMMAND_OUTCOME_UNKNOWN') {
      _uncertain(op);
      return false;
    }
    if (op.phase == OperationPhase.accepted) return false;
    if (op.turn != null && payload['code'] == 'THREAD_DELETED') {
      _applyWorkspace(_workspace, {op.threadId});
      _coordinator.fetchThreads();
      return true;
    }
    final message = (payload['message'] ?? payload['error'])?.toString();
    if (!_failCommand(op, OperationPhase.rejected, message ?? 'run.rejected')) {
      return false;
    }
    if (op.approvalId != null) _coordinator.fetchApprovals();
    _coordinator.fetchThreads();
    return true;
  }

  void _uncertain(RunOperation op) {
    if (!_coordinator.isCurrent || op.phase == OperationPhase.unknown) return;
    _transition(op, OperationPhase.unknown, 'run.sync_pending');
    _coordinator.reconcile(op);
    _publish();
  }

  void _disconnectCommands() {
    for (final op in _commands.all) {
      if (op.busy) {
        _transition(op, OperationPhase.unknown, 'run.disconnected_sync');
      }
    }
  }

  void _forgetThread(String thread) {
    _coordinator.remove(thread);
    if (thread == _selected) _select(null);
    for (final op in _commands.all) {
      if (op.threadId == thread) _commands.remove(op);
    }
  }

  // The run ID is generated once per turn. Never match by text, position or
  // the replay page's command ID. Keep the echo until real input is visible.
  void _observeExecution(ZoraEvent event, RunTimelineState run) {
    for (final op in _commands.all) {
      if (op.runId != event.runId || op.threadId != event.threadId) continue;
      if (op.turn != null) {
        final user =
            event.type.startsWith('message.') &&
            event.payload['role'] == 'user' &&
            (run.messages[event.payload['message_id']]?.isNotEmpty == true ||
                (event.type == 'message.completed' &&
                    event.payload['attachments'] is List));
        if (user) {
          _commands.remove(op);
        } else if (run.isTerminal) {
          // run.started commits input before publishing message deltas. A
          // quick stop can interrupt those deltas, including on reconnect.
          if (op.phase == OperationPhase.confirmedByEvent) {
            _coordinator.refreshHistory(op.threadId);
          } else {
            _commands.remove(op);
          }
        } else if (event.type == 'run.started') {
          _transition(op, OperationPhase.confirmedByEvent);
        }
        continue;
      }
      if (event.seq <= op.afterSeq) continue;
      final confirmed = switch (op.commandType) {
        'run.pause' =>
          event.type == 'run.paused' ||
              (event.type == 'run.status_changed' && run.runStatus == 'paused'),
        'run.resume' =>
          event.type == 'run.resumed' ||
              (event.type == 'run.status_changed' &&
                  run.runStatus == 'running'),
        'run.model.set' =>
          event.type == 'run.model_changed' &&
              event.payload['model_id'] == op.value,
        'approval.resolve' =>
          (event.type == 'approval.resolved' ||
                  event.type == 'approval.expired') &&
              event.payload['approval_id'] == op.approvalId,
        _ => false,
      };
      if (confirmed || run.isTerminal) _commands.remove(op);
    }
  }

  void _renamed(String id, Object? title) {
    for (final op in _commands.all) {
      if (op.commandType == 'thread.rename' &&
          op.threadId == id &&
          op.value == title) {
        _commands.remove(op);
      }
    }
  }

  // Finishing a calibration releases the UI for another explicit action.
  // Never turn an uncertain write into an automatic retry.
  void _reconciled(String run) {
    for (final op in _commands.all) {
      if (op.runId == run &&
          op.turn == null &&
          op.approvalId == null &&
          op.phase == OperationPhase.unknown) {
        _commands.remove(op);
      }
    }
  }

  void _reconcileWorkspace() {
    for (final op in _commands.all) {
      final row = _thread(op.threadId);
      if (op.commandType == 'thread.rename' && row?['title'] == op.value ||
          op.phase == OperationPhase.unknown &&
              op.runId == null &&
              row != null) {
        _commands.remove(op);
      }
    }
  }

  void _reconcileApprovals() {
    for (final op in _commands.all) {
      if (op.approvalId == null) continue;
      if (op.phase == OperationPhase.unknown ||
          !_workspace.approvals.any((row) => row['id'] == op.approvalId)) {
        _commands.remove(op);
      }
    }
  }
}
