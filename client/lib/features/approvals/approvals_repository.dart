/// Approval-only commands. The shared Runs projection owns the list, matching
/// receipts and event subscription. Borrow the same application transport.
library;

import '../../agent_client/agent_transport.dart';

/// Commands for the approvals feature (transport only).
class ApprovalsRepository {
  ApprovalsRepository({required this._client});

  final AgentTransport _client;

  void fetchPending() => _client.fetchPendingApprovals();

  void resolve(
    String approvalId,
    String decision, {
    required String runId,
    required String toolCallId,
  }) {
    _client.resolveApproval(
      approvalId,
      decision,
      runId: runId,
      toolCallId: toolCallId,
    );
  }
}
