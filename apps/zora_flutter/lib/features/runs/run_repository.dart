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
/// Mutation futures report local dispatch only. Supply a fresh `commandId`
/// for each action to correlate its reply on [events]. Keep uncertain outcomes
/// pending until the Runtime confirms them. See [AgentTransport] for failures.
class RunRepository {
  /// Injects the application-owned or test-provided transport.
  RunRepository({required AgentTransport client}) : _client = client;

  final AgentTransport _client;

  /// Borrowed broadcast stream; see [AgentTransport.events] for replay and ordering.
  Stream<ZoraEvent> get events => _client.events;

  /// Current dataset identity. Keep cursors only while this value is equal.
  Object get runScope => _client.runScope;

  /// Connection and identity transitions without a guaranteed initial value.
  Stream<bool> get connectionStatus => _client.connectionStatus;

  /// Local Skill presentation capability; not Runtime authorization.
  bool get supportsSkillSelection => _client.supportsSkillManagement;

  /// Connection snapshot, not an indication of history completeness.
  bool get isConnected => _client.isConnected;

  /// Configured endpoint; not proof of connection.
  String get agentUrl => _client.serverUrl;

  /// Requests canonical sidebar summaries, optionally correlated by [commandId].
  void fetchThreads({String? commandId}) =>
      _client.fetchThreads(commandId: commandId);

  /// Creates an empty thread. The first message may also create it implicitly.
  Future<bool> createThread(
    String threadId, {
    String? title,
    String? commandId,
  }) => _client.createThread(threadId, title: title, commandId: commandId);

  /// Requests a title change without modifying execution history.
  Future<bool> renameThread(
    String threadId,
    String title, {
    String? commandId,
  }) => _client.renameThread(threadId, title, commandId: commandId);

  /// Requests deletion. Wait for confirmation before removing the timeline.
  Future<bool> deleteThread(String threadId, {String? commandId}) =>
      _client.deleteThread(threadId, commandId: commandId);

  /// Requests execution summaries for one conversation.
  void fetchRuns(String threadId) => _client.fetchRuns(threadId);

  /// Requests a page ending before [beforeId], or the newest page.
  /// [commandId] correlates a single response or error across manual retries.
  void fetchThreadMessages(
    String threadId, {
    String? beforeId,
    String? commandId,
  }) => _client.fetchThreadMessages(
    threadId,
    beforeId: beforeId,
    commandId: commandId,
  );

  /// Requests pending approvals; missing response is not an empty list.
  /// [commandId] distinguishes the current list from an obsolete reply.
  void fetchPendingApprovals({String? commandId}) =>
      _client.fetchPendingApprovals(commandId: commandId);

  /// Requests one V2 page. The reducer tracks the contiguous sequence.
  void replayRun(
    String runId, {
    required String commandId,
    required int fromSeq,
    int? throughSeq,
  }) => _client.replayRun(
    runId,
    commandId: commandId,
    fromSeq: fromSeq,
    throughSeq: throughSeq,
  );

  /// Requests cancellation without marking the run complete.
  Future<bool> cancelRun(String runId, {String? commandId}) =>
      _client.cancelRun(runId, commandId: commandId);

  /// Requests the model catalogue without activation.
  void fetchModels() => _client.fetchModels();

  /// Requests pause; observe Runtime-confirmed status.
  Future<bool> pauseRun(String runId, {String? commandId}) =>
      _client.pauseRun(runId, commandId: commandId);

  /// Requests resume; never automatically repeat uncertain execution.
  Future<bool> resumeRun(String runId, {String? commandId}) =>
      _client.resumeRun(runId, commandId: commandId);

  /// Requests a configured model; observe resulting model-change events.
  Future<bool> setRunModel(String runId, String modelId, {String? commandId}) =>
      _client.setRunModel(runId, modelId, commandId: commandId);

  /// Forwards input and options; see [AgentTransport.createRun] for dispatch,
  /// asynchronous failure, parameter, and retry semantics. True is not completion.
  Future<bool> createRun(
    String prompt, {
    required String runId,
    required String threadId,
    String? commandId,
    List<Map<String, dynamic>>? input,
    String? modelId,
    Map<String, dynamic>? skillSelection,
    String privacyMode = 'allow_cloud',
  }) {
    return _client.createRun(
      prompt,
      runId: runId,
      threadId: threadId,
      commandId: commandId,
      input: input,
      modelId: modelId,
      skillSelection: skillSelection,
      privacyMode: privacyMode,
    );
  }

  /// Submits explicit approval/denial; confirm through Runtime resolution.
  Future<bool> resolveApproval(
    String approvalId,
    String decision, {
    required String runId,
    required String toolCallId,
    String? commandId,
  }) {
    return _client.resolveApproval(
      approvalId,
      decision,
      runId: runId,
      toolCallId: toolCallId,
      commandId: commandId,
    );
  }

  /// Requests host-side artifact reveal, not local file read or transfer.
  void revealArtifact(String path) => _client.revealArtifact(path);
}
