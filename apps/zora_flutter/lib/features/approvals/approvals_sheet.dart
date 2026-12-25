/// 审批弹层宿主。
///
/// # 本文件包含
/// - [showApprovalsSheet]：Dialog + [ListenableBuilder] + [ApprovalsPanel]
/// - 列表随 [listenable]（通常是 [RunViewModel]）刷新
///
/// # 未来扩展
/// - 改为侧滑 Drawer / 右栏 Inspector 时，复用 [ApprovalsPanel] 即可
/// - 桌面快捷键打开：在 shell 绑定 Intent 后调用本函数
library;

import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../ui/shell_layout.dart';
import 'widgets/approvals_panel.dart';

/// Modal host for [ApprovalsPanel], rebuilds when [listenable] notifies.
Future<void> showApprovalsSheet({
  required BuildContext context,
  required Listenable listenable,
  required List<Map<String, dynamic>> Function() approvalsOf,
  required void Function(String approvalId, String decision) onResolve,
  void Function(String threadId)? onOpenThread,
}) {
  Widget panel(BuildContext ctx) {
    return ListenableBuilder(
      listenable: listenable,
      builder: (context, _) {
        final approvals = approvalsOf();
        return ApprovalsPanel(
          approvals: approvals,
          onResolve: onResolve,
          onOpenThread: onOpenThread == null
              ? null
              : (threadId) {
                  Navigator.of(ctx).pop();
                  onOpenThread(threadId);
                },
          onClose: () => Navigator.of(ctx).pop(),
        );
      },
    );
  }

  final compact = ShellLayout.isCompact(MediaQuery.sizeOf(context).width);
  if (compact) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: ShadTheme.of(context).colorScheme.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.8,
          child: panel(ctx),
        );
      },
    );
  }

  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) {
      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 48, vertical: 48),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 480, maxHeight: 560),
          decoration: BoxDecoration(
            color: ShadTheme.of(ctx).colorScheme.background,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: ShadTheme.of(ctx).colorScheme.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.15),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: panel(ctx),
          ),
        ),
      );
    },
  );
}
