/// Approvals feature 的命令封装。
///
/// # 本文件包含
/// - fetchPending / resolve → [AgentClient]
///
/// # 说明
/// 当前列表数据仍由 [RunViewModel]（workspace reduce）持有，避免双订阅。
/// 本 Repository 供「只做审批、不进 runs」的场景或测试注入。
///
/// # 未来扩展
/// - 若审批成为独立大模块：可让 ApprovalsViewModel 独占订阅
///   `approval.*` 事件，并从 RunViewModel 拆出列表状态
/// - 批量 resolve、远程审批 actor：在此加 API
library;

import '../../agent_client/agent_client.dart';

/// Commands for the approvals feature (transport only).
class ApprovalsRepository {
  ApprovalsRepository({AgentClient? client})
    : _client = client ?? AgentClient();

  final AgentClient _client;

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
