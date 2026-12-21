/// Runs feature 的数据访问层。
///
/// # 本文件包含
/// - 对 [AgentClient] 的薄封装：list / create / replay / resolve approval
/// - 暴露 `events` / `connectionStatus` 供 [RunViewModel] 订阅
///
/// # 不包含
/// - 状态归约（[EventReducer]）
/// - UI / ChangeNotifier
///
/// # 未来扩展
/// - 本地缓存 runs 列表（SQLite / shared_preferences）可写在本层
/// - 新增 `run.cancel` / `run.pause` 时：AgentClient 加方法 → 这里转调
/// - 勿在 Repository 持有 `BuildContext` 或调用 `setState`
library;

import '../../agent_client/agent_client.dart';

/// Feature-facing API over [AgentClient] for runs / approvals / timeline.
class RunRepository {
  RunRepository({AgentClient? client}) : _client = client ?? AgentClient();

  final AgentClient _client;

  Stream<ZoraEvent> get events => _client.events;
  Stream<bool> get connectionStatus => _client.connectionStatus;
  bool get supportsSkillSelection => _client.supportsSkillManagement;
  bool get isConnected => _client.isConnected;
  String get agentUrl => _client.serverUrl;

  void fetchRuns() => _client.fetchRuns();

  void deleteRun(String runId) => _client.deleteRun(runId);

  void fetchPendingApprovals() => _client.fetchPendingApprovals();

  void replayRun(String runId) => _client.replayRun(runId);

  void fetchModels() => _client.fetchModels();

  void pauseRun(String runId) => _client.pauseRun(runId);

  void resumeRun(String runId) => _client.resumeRun(runId);

  void setRunModel(String runId, String modelId) =>
      _client.setRunModel(runId, modelId);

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

  void resolveApproval(String approvalId, String decision) {
    _client.resolveApproval(approvalId, decision);
  }

  void revealArtifact(String path) => _client.revealArtifact(path);
}
