import 'dart:async';

import '../../../agent_client/models.dart';
import '../../../agent_client/run_operation.dart';

/// Owns command lifetimes in one projection scope. The projection publishes
/// changes atomically with any correlated event, never from a second stream.
final class RunOperationTracker {
  RunOperationTracker(this.onTimeout);

  final void Function(RunOperation) onTimeout;
  final _timers = <String, Timer>{};
  Map<String, RunOperation> _operations = const {};
  Map<String, RunOperation> get snapshot => _operations;
  Iterable<RunOperation> get all => snapshot.values;

  RunOperation? turnFor(String threadId) =>
      all.where((op) => op.turn != null && op.threadId == threadId).firstOrNull;

  /// Reserve before starting async dispatch, including signing on paired paths.
  bool begin(RunOperation next) {
    final previous = all
        .where(
          (op) =>
              op.commandType == next.commandType &&
              op.targetId == next.targetId,
        )
        .firstOrNull;
    if (previous != null) {
      if (previous.busy) return false;
      remove(previous);
    }
    _put(next);
    _timers[next.commandId] = Timer(const Duration(seconds: 30), () {
      final current = snapshot[next.commandId];
      if (current != null && current.busy) onTimeout(current);
    });
    return true;
  }

  void _put(RunOperation op) {
    _operations = Map.unmodifiable({...snapshot, op.commandId: op});
  }

  /// Async callbacks must still own the same operation after each await.
  void update(RunOperation op, OperationPhase phase, [String? message]) {
    if (!identical(snapshot[op.commandId], op) ||
        !op.busy ||
        op.phase == phase) {
      return;
    }
    final changed = op.transition(phase, message);
    if (!changed.busy || phase == OperationPhase.unknown) {
      _timers.remove(op.commandId)?.cancel();
    }
    _put(changed);
  }

  /// Only old Runtime create errors may omit a command ID. Their original
  /// execution and thread IDs together still uniquely identify the attempt.
  RunOperation? match(ZoraEvent event) {
    final p = event.payload as Map;
    final id = p['command_id'] ?? event.commandId;
    final type = p['command_type'];
    final thread = p['thread_id'] ?? event.threadId;
    final run = p['run_id'] ?? event.runId;
    final op =
        id == null &&
            thread is String &&
            run is String &&
            event.type != 'command.ack'
        ? turnFor(thread)
        : snapshot[id];
    if (op == null ||
        !op.busy ||
        (type != op.commandType &&
            !(type == 'device.command' && op.turn != null)) ||
        (thread != null && thread != op.threadId) ||
        (run != null && op.runId != null && run != op.runId) ||
        (p['approval_id'] != null && p['approval_id'] != op.approvalId) ||
        (p['tool_call_id'] != null && p['tool_call_id'] != op.toolCallId)) {
      return null;
    }
    return op;
  }

  void remove(RunOperation op) {
    if (!identical(snapshot[op.commandId], op)) return;
    _timers.remove(op.commandId)?.cancel();
    _operations = Map.unmodifiable({...snapshot}..remove(op.commandId));
  }

  void clear() {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    _operations = const {};
  }
}
