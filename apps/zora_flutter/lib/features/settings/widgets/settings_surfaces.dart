/// 设置页语义表面色板助手（从当前 ShadTheme 与亮暗模式派生 4 级 Tonal 层级）。
///
/// 避免硬编码 Sage 十六进制颜色，自动兼容 Slate 主题、Dark 模式与 Material You 动态取色。
library;

import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

@immutable
class SettingsSurfacePalette {
  final Color surface;
  final Color surfaceLow;
  final Color surfaceContainer;
  final Color surfaceVariant;
  final Color primaryContainer;
  final Color spotlightFill;
  final Color errorContainer;
  final Color outline;
  final Color primary;
  final Color primaryForeground;
  final Color foreground;
  final Color mutedForeground;
  final Color destructive;

  const SettingsSurfacePalette({
    required this.surface,
    required this.surfaceLow,
    required this.surfaceContainer,
    required this.surfaceVariant,
    required this.primaryContainer,
    required this.spotlightFill,
    required this.errorContainer,
    required this.outline,
    required this.primary,
    required this.primaryForeground,
    required this.foreground,
    required this.mutedForeground,
    required this.destructive,
  });

  factory SettingsSurfacePalette.of(BuildContext context) {
    final theme = ShadTheme.of(context);
    final cs = theme.colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (isDark) {
      final surface = cs.background;
      final surfaceLow = cs.card;
      final surfaceContainer = cs.muted;
      final surfaceVariant = Color.alphaBlend(
        cs.foreground.withValues(alpha: 0.08),
        cs.muted,
      );
      final primaryContainer = Color.alphaBlend(
        cs.primary.withValues(alpha: 0.24),
        surfaceLow,
      );
      final spotlightFill = Color.alphaBlend(
        cs.primary.withValues(alpha: 0.14),
        surfaceLow,
      );
      final errorContainer = Color.alphaBlend(
        cs.destructive.withValues(alpha: 0.22),
        surfaceLow,
      );

      return SettingsSurfacePalette(
        surface: surface,
        surfaceLow: surfaceLow,
        surfaceContainer: surfaceContainer,
        surfaceVariant: surfaceVariant,
        primaryContainer: primaryContainer,
        spotlightFill: spotlightFill,
        errorContainer: errorContainer,
        outline: cs.border,
        primary: cs.primary,
        primaryForeground: cs.primaryForeground,
        foreground: cs.foreground,
        mutedForeground: cs.mutedForeground,
        destructive: cs.destructive,
      );
    }

    final surface =
        cs.card.computeLuminance() > cs.background.computeLuminance()
            ? cs.card
            : cs.background;
    final surfaceLow = Color.alphaBlend(
      cs.muted.withValues(alpha: 0.58),
      surface,
    );
    final surfaceContainer = Color.alphaBlend(
      cs.muted.withValues(alpha: 0.88),
      surface,
    );
    final surfaceVariant = Color.alphaBlend(
      cs.border.withValues(alpha: 0.45),
      cs.muted,
    );
    final primaryContainer = Color.alphaBlend(
      cs.primary.withValues(alpha: 0.16),
      surface,
    );
    final spotlightFill = Color.alphaBlend(
      cs.primary.withValues(alpha: 0.08),
      surface,
    );
    final errorContainer = Color.alphaBlend(
      cs.destructive.withValues(alpha: 0.14),
      surface,
    );

    return SettingsSurfacePalette(
      surface: surface,
      surfaceLow: surfaceLow,
      surfaceContainer: surfaceContainer,
      surfaceVariant: surfaceVariant,
      primaryContainer: primaryContainer,
      spotlightFill: spotlightFill,
      errorContainer: errorContainer,
      outline: cs.border,
      primary: cs.primary,
      primaryForeground: cs.primaryForeground,
      foreground: cs.foreground,
      mutedForeground: cs.mutedForeground,
      destructive: cs.destructive,
    );
  }
}
