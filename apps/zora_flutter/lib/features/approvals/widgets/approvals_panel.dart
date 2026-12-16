/// 待审批列表面板（展示 + 回调，无网络）。
///
/// # 本文件包含
/// - 空态 / 列表卡片（summary、command/path、跳转 run）
/// - 批准 / 拒绝 → [onResolve]（由调用方转到 ViewModel）
///
/// # 未来扩展
/// - 卡片字段与 Runtime `approval.list` schema 对齐时改强类型 model
/// - 与 timeline 内嵌审批卡共享视觉：抽 `ApprovalCard` 到本目录
/// - 乐观更新：可在父级 resolve 后立即从 list 移除 id
library;

import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../ui/widgets/zora_icon_button.dart';

/// Renders pending approvals; data owned by workspace state (e.g. RunViewModel).
class ApprovalsPanel extends StatelessWidget {
  final List<Map<String, dynamic>> approvals;
  final void Function(String approvalId, String decision) onResolve;
  final void Function(String runId)? onOpenRun;
  final VoidCallback? onClose;

  const ApprovalsPanel({
    super.key,
    required this.approvals,
    required this.onResolve,
    this.onOpenRun,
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
                  '待审批 (${approvals.length})',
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
                  tooltip: '关闭',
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
                    '当前没有待处理审批',
                    style: TextStyle(
                      color: theme.colorScheme.mutedForeground,
                      fontSize: 13,
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: approvals.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    return _ApprovalCard(
                      approval: approvals[index],
                      onResolve: onResolve,
                      onOpenRun: onOpenRun,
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
  final void Function(String approvalId, String decision) onResolve;
  final void Function(String runId)? onOpenRun;

  const _ApprovalCard({
    required this.approval,
    required this.onResolve,
    this.onOpenRun,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final id = approval['id']?.toString() ?? '';
    final runId = approval['runId']?.toString() ??
        approval['run_id']?.toString() ??
        '';
    final summary = approval['summary']?.toString() ?? '需要审批的操作';
    final details = approval['details'];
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
          if (runId.isNotEmpty) ...[
            const SizedBox(height: 8),
            GestureDetector(
              onTap: onOpenRun != null ? () => onOpenRun!(runId) : null,
              child: Text(
                'Run: $runId',
                style: TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  color: theme.colorScheme.primary,
                  decoration: onOpenRun != null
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
              ShadButton.outline(
                size: ShadButtonSize.sm,
                onPressed: id.isEmpty
                    ? null
                    : () => onResolve(id, 'denied'),
                child: Text(
                  '拒绝',
                  style: TextStyle(
                    color: theme.colorScheme.destructive,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              ShadButton(
                size: ShadButtonSize.sm,
                onPressed: id.isEmpty
                    ? null
                    : () => onResolve(id, 'approved'),
                child: const Text('批准'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
