/// Progress of a single explicit user action. Only a definitive failure permits
/// retry. A socket write, timeout or disconnect cannot establish execution.
enum OperationPhase {
  submitting('submitting'),
  awaitingAck('awaiting_ack'),
  accepted('accepted'),
  confirmedByEvent('confirmed'),
  unknown('unknown'),
  dispatchFailed('dispatch_failed'),
  rejected('rejected');

  const OperationPhase(this.label);
  final String label;
}

/// Detached presentation data for a locally submitted user message.
/// No sequence number or persistent message identity is assigned locally.
typedef PendingTurn = ({
  String text,
  int createdAt,
  String? modelId,
  String privacyMode,
  Map<String, dynamic>? skillSelection,
  Map<String, dynamic> echo,
});

/// One immutable command receipt. [commandId] is also the signed request ID.
/// [runId] identifies a unique execution even for identical consecutive prompts.
final class RunOperation {
  const RunOperation({
    required this.commandId,
    required this.commandType,
    required this.threadId,
    this.runId,
    this.approvalId,
    this.toolCallId,
    this.turn,
    this.value,
    this.afterSeq = 0,
    this.phase = OperationPhase.submitting,
    this.message,
  });

  final String commandId;
  final String commandType;
  final String threadId;
  final String? runId;
  final String? approvalId;
  final String? toolCallId;
  final PendingTurn? turn;
  final String? value;

  /// The command cannot be confirmed by an event already known at dispatch.
  final int afterSeq;
  final OperationPhase phase;
  final String? message;

  String get targetId =>
      turn != null ? threadId : approvalId ?? runId ?? threadId;
  bool get failed =>
      phase == OperationPhase.dispatchFailed ||
      phase == OperationPhase.rejected;
  bool get busy => !failed && phase != OperationPhase.confirmedByEvent;

  RunOperation transition(OperationPhase next, [String? reason]) =>
      RunOperation(
        commandId: commandId,
        commandType: commandType,
        threadId: threadId,
        runId: runId,
        approvalId: approvalId,
        toolCallId: toolCallId,
        turn: turn,
        value: value,
        afterSeq: afterSeq,
        phase: next,
        message: reason,
      );
}

/// Runtime statuses only. Unknown wire values never imply completion.
enum RunStatus {
  pending('pending'),
  running('running'),
  waitingForApproval('waiting_for_approval'),
  waitingForUserInput('waiting_for_user_input'),
  paused('paused'),
  completed('completed'),
  failed('failed'),
  cancelled('cancelled'),
  unknown('unknown');

  const RunStatus(this.wire);
  final String wire;

  static RunStatus parse(Object? value) => values.firstWhere(
    (status) => status.wire == value,
    orElse: () => unknown,
  );

  bool get isTerminal =>
      this == completed || this == failed || this == cancelled;
}
