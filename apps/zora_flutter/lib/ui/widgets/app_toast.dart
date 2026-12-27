/// 应用级 Toast 统一入口。
///
/// # 本文件包含
/// - [AppToast]：基于 shadcn [ShadToast] 的样式统一封装
/// - success / info / error / loading 变体
///
/// # 放置约定
/// - **跨 feature、无业务 id 的通用 UI** → `lib/ui/widgets/`
/// - **主题 token / 全局 toastTheme** → `lib/theme.dart`（未来可迁 `ui/theme/`）
/// - **带 runId / 审批等业务语义的组件** → 放对应 `features/<name>/widgets/`
///
/// 业务页禁止再直接 `ShadToaster.of(context).show(ShadToast(...))`，
/// 一律走 [AppToast.show] 以保证样式一致。
library;

import 'package:flutter/material.dart';
import 'package:zora_flutter/l10n/l10n.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

enum ToastKind { info, success, error, loading }

/// Unified toast API for the Flutter app.
class AppToast {
  AppToast._();

  static void show(
    BuildContext context, {
    String? title,
    required String message,
    ToastKind kind = ToastKind.info,
    Duration? duration,
  }) {
    final theme = ShadTheme.of(context);
    final scheme = theme.colorScheme;

    final Color accent;
    final IconData icon;
    switch (kind) {
      case ToastKind.success:
        accent = const Color(0xFF10B981);
        icon = Icons.check_circle_rounded;
        break;
      case ToastKind.error:
        accent = scheme.destructive;
        icon = Icons.error_rounded;
        break;
      case ToastKind.loading:
        accent = scheme.primary;
        icon = Icons.hourglass_top_rounded;
        break;
      case ToastKind.info:
        accent = scheme.primary;
        icon = Icons.info_outline_rounded;
        break;
    }

    final effectiveTitle =
        title ??
        switch (kind) {
          ToastKind.success => context.l10n.appSuccess,
          ToastKind.error => context.l10n.appError,
          ToastKind.loading => context.l10n.appLoading,
          ToastKind.info => null,
        };

    final durationEffective =
        duration ??
        (kind == ToastKind.loading
            ? const Duration(seconds: 2)
            : const Duration(seconds: 3));

    final ShadToast toast;
    if (effectiveTitle != null) {
      toast = ShadToast(
        duration: durationEffective,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: accent),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                effectiveTitle,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: scheme.foreground,
                ),
              ),
            ),
          ],
        ),
        description: Text(
          message,
          style: TextStyle(
            fontSize: 12.5,
            height: 1.35,
            color: scheme.mutedForeground,
          ),
        ),
      );
    } else {
      toast = ShadToast(
        duration: durationEffective,
        description: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(icon, size: 16, color: accent),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: scheme.foreground,
                ),
              ),
            ),
          ],
        ),
      );
    }

    ShadToaster.of(context).show(toast);
  }

  static void info(BuildContext context, String message, {String? title}) =>
      show(context, message: message, title: title, kind: ToastKind.info);

  static void success(BuildContext context, String message, {String? title}) =>
      show(context, message: message, title: title, kind: ToastKind.success);

  static void error(BuildContext context, String message, {String? title}) =>
      show(context, message: message, title: title, kind: ToastKind.error);

  static void loading(BuildContext context, String message, {String? title}) =>
      show(context, message: message, title: title, kind: ToastKind.loading);
}
