/// 待审批列表面板（展示 + 回调，无网络）。
///
/// # 本文件包含
/// - 空态 / 列表卡片（summary、command/path、跳转 run）
/// - 批准 / 拒绝 → [onResolve]（由调用方转到 ViewModel）
///
/// # 未来扩展
/// - 卡片字段与 Runtime `approval.list` schema 对齐时改强类型 model
/// - 与 timeline 内嵌审批卡共享视觉：抽 `ApprovalCard` 到本目录
/// - Keep the row disabled until the Runtime confirms or rejects the decision.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/l10n/l10n.dart';
import 'package:zora_flutter/ui/components/components.dart';

import '../../runs/run_providers.dart';
import '../../runs/state/workspace_models.dart';

/// Shared projection reader for the compact tab and the desktop dialog.
class WorkspaceApprovals extends ConsumerWidget {
  const WorkspaceApprovals({
    super.key,
    required this.onResolve,
    this.onOpenThread,
    this.onClose,
  });

  final void Function(String approvalId, String decision) onResolve;
  final ValueChanged<String>? onOpenThread;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (approvals, operations) = ref.watch(
      runProjectionProvider.select(
        (s) => (s.workspace.approvals, s.operations),
      ),
    );
    return ApprovalsPanel(
      approvals: approvals,
      resolving: {
        for (final op in operations.values)
          if (op.commandType == 'approval.resolve' && op.busy) op.targetId,
      },
      onResolve: onResolve,
      onOpenThread: onOpenThread,
      onClose: onClose,
    );
  }
}

/// Renders pending approvals; data owned by workspace state (e.g. RunActions).
class ApprovalsPanel extends StatelessWidget {
  final List<Map<String, dynamic>> approvals;
  final Set<String> resolving;
  final void Function(String approvalId, String decision) onResolve;
  final void Function(String threadId)? onOpenThread;
  final VoidCallback? onClose;

  const ApprovalsPanel({
    super.key,
    required this.approvals,
    this.resolving = const {},
    required this.onResolve,
    this.onOpenThread,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
          child: Row(
            children: [
              Icon(
                Icons.gavel_rounded,
                size: 18,
                color: theme.colorScheme.destructive,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.l10n.approvalPendingTitle(approvals.length),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.foreground,
                  ),
                ),
              ),
              if (onClose != null)
                ZoraIconButton(
                  icon: Icons.close_rounded,
                  iconSize: 18,
                  size: 30,
                  tooltip: context.l10n.approvalClosePanel,
                  onPressed: onClose,
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: approvals.isEmpty
              ? Center(
                  child: Text(
                    context.l10n.approvalEmptyPanel,
                    style: TextStyle(
                      color: theme.colorScheme.mutedForeground,
                      fontSize: 13,
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: approvals.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    return _ApprovalCard(
                      approval: approvals[index],
                      resolving: resolving.contains(approvals[index]['id']),
                      onResolve: onResolve,
                      onOpenThread: onOpenThread,
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _ApprovalCard extends StatelessWidget {
  final Map<String, dynamic> approval;
  final bool resolving;
  final void Function(String approvalId, String decision) onResolve;
  final void Function(String threadId)? onOpenThread;

  const _ApprovalCard({
    required this.approval,
    required this.resolving,
    required this.onResolve,
    this.onOpenThread,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final request = ApprovalSummary(approval);
    final id = request.id ?? '';
    final threadId = request.threadId ?? '';
    final summary = request.summary ?? context.l10n.approvalActionRequired;
    final details = request.details;
    String detailText = '';
    if (details is Map) {
      detailText =
          (details['command'] ?? details['path'] ?? details['toolName'] ?? '')
              .toString();
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.destructive.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.destructive.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            summary,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 13,
              color: theme.colorScheme.foreground,
            ),
          ),
          if (detailText.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: theme.colorScheme.muted,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                detailText,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  color: theme.colorScheme.foreground,
                ),
              ),
            ),
          ],
          if (threadId.isNotEmpty) ...[
            const SizedBox(height: 8),
            GestureDetector(
              onTap: onOpenThread != null
                  ? () => onOpenThread!(threadId)
                  : null,
              child: Text(
                context.l10n.approvalViewChat,
                style: TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  color: theme.colorScheme.primary,
                  decoration: onOpenThread != null
                      ? TextDecoration.underline
                      : TextDecoration.none,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              ZoraButton(
                variant: ZoraButtonVariant.danger,
                small: true,
                onPressed: id.isEmpty || resolving
                    ? null
                    : () => onResolve(id, 'denied'),
                child: Text(context.l10n.approvalRejectAction),
              ),
              const SizedBox(width: 10),
              ZoraButton(
                small: true,
                onPressed: id.isEmpty || resolving
                    ? null
                    : () => onResolve(id, 'approved'),
                child: Text(context.l10n.approvalApproveAction),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
