/// Runs feature data-access boundary. Adapts [AgentTransport] without owning
/// connection lifecycle, event reduction, or presentation state.
library;

import '../../agent_client/agent_transport.dart';
import '../../agent_client/models.dart';

/// Gateway for run lists, timelines, approvals, and model catalogue.
///
/// The application owns the injected transport. This repository borrows it;
/// constructing a gateway neither connects nor subscribes. Command dispatch
/// does not confirm execution, retry effects, or change authorization.
class RunRepository {
  /// Injects the application-owned or test-provided transport.
  RunRepository({required AgentTransport client}) : _client = client;

  final AgentTransport _client;

  /// Borrowed broadcast stream; see [AgentTransport.events] for replay and ordering.
  Stream<ZoraEvent> get events => _client.events;

  /// Connection transitions without a guaranteed initial value.
  Stream<bool> get connectionStatus => _client.connectionStatus;

  /// Local Skill presentation capability; not Runtime authorization.
  bool get supportsSkillSelection => _client.supportsSkillManagement;

  /// Connection snapshot, not an indication of history completeness.
  bool get isConnected => _client.isConnected;

  /// Configured endpoint; not proof of connection.
  String get agentUrl => _client.serverUrl;

  /// Requests summaries; observe the asynchronous response.
  void fetchRuns() => _client.fetchRuns();

  /// Requests deletion; await confirmed Runtime result before removing state.
  void deleteRun(String runId) => _client.deleteRun(runId);

  /// Requests pending approvals; missing response is not an empty list.
  void fetchPendingApprovals() => _client.fetchPendingApprovals();

  /// Requests history from zero; no current completion acknowledgment.
  void replayRun(String runId) => _client.replayRun(runId);

  /// Requests the model catalogue without activation.
  void fetchModels() => _client.fetchModels();

  /// Requests pause; observe Runtime-confirmed status.
  void pauseRun(String runId) => _client.pauseRun(runId);

  /// Requests resume; never automatically repeat uncertain execution.
  void resumeRun(String runId) => _client.resumeRun(runId);

  /// Requests a configured model; observe resulting model-change events.
  void setRunModel(String runId, String modelId) =>
      _client.setRunModel(runId, modelId);

  /// Forwards input and options; see [AgentTransport.createRun] for dispatch,
  /// asynchronous failure, parameter, and retry semantics. True is not completion.
  Future<bool> createRun(
    String prompt, {
    String? runId,
    List<Map<String, dynamic>>? input,
    String? modelId,
    Map<String, dynamic>? skillSelection,
    String privacyMode = 'allow_cloud',
  }) {
    return _client.createRun(
      prompt,
      runId: runId,
      input: input,
      modelId: modelId,
      skillSelection: skillSelection,
      privacyMode: privacyMode,
    );
  }

  /// Submits explicit approval/denial; confirm through Runtime resolution.
  void resolveApproval(String approvalId, String decision) {
    _client.resolveApproval(approvalId, decision);
  }

  /// Requests host-side artifact reveal, not local file read or transfer.
  void revealArtifact(String path) => _client.revealArtifact(path);
}
