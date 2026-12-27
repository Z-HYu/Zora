/// Modal host for the shared workspace approval list.
library;

import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../ui/shell_layout.dart';
import 'widgets/approvals_panel.dart';

/// Opens a live approval sheet without taking ownership of the projection.
Future<void> showApprovalsSheet({
  required BuildContext context,
  required void Function(String approvalId, String decision) onResolve,
  void Function(String threadId)? onOpenThread,
}) {
  Widget panel(BuildContext ctx) => WorkspaceApprovals(
    onResolve: onResolve,
    onOpenThread: onOpenThread == null
        ? null
        : (threadId) {
            Navigator.of(ctx).pop();
            onOpenThread(threadId);
          },
    onClose: () => Navigator.of(ctx).pop(),
  );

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
