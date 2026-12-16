/// Zora 全局主题与色板。
///
/// # 本文件包含
/// - Slate / 品牌色常量
/// - [ZoraTheme.getLightTheme] / [getDarkTheme]（含 dynamic Material You）
/// - 兼容别名 lightTheme / darkTheme
///
/// # 未来扩展
/// - 迁到 `ui/theme/theme.dart` + `tokens.dart`（design tokens）
/// - 组件级变体（RiskBadge 色）可放同目录
/// - 勿在业务 feature 内复制 ThemeData
library;

import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class ZoraTheme {
  static const Color slate50 = Color(0xFFF8FAFC);
  static const Color slate100 = Color(0xFFF1F5F9);
  static const Color slate200 = Color(0xFFE2E8F0);
  static const Color slate300 = Color(0xFFCBD5E1);
  static const Color slate400 = Color(0xFF94A3B8);
  static const Color slate500 = Color(0xFF64748B);
  static const Color slate800 = Color(0xFF1E293B);
  static const Color slate900 = Color(0xFF0F172A);
  static const Color slate950 = Color(0xFF020617);

  static const Color blue500 = Color(0xFF3B82F6);
  static const Color blue600 = Color(0xFF2563EB);

  static const BorderRadius pillRadius = BorderRadius.all(Radius.circular(999));

  static ShadThemeData _buildShadTheme({
    required ShadColorScheme customScheme,
    required ShadTextTheme textTheme,
    required double toastShadowAlpha,
    required double toastShadowBlur,
    required double toastShadowOffsetY,
  }) {
    final hoverTint = customScheme.accent.withValues(alpha: 0.65);
    final activeTint = customScheme.accent;
    final pillNoBorder = ShadDecoration(
      border: ShadBorder.all(radius: pillRadius, width: 0),
    );
    final pillOutlineBorder = ShadDecoration(
      border: ShadBorder.all(
        radius: pillRadius,
        color: customScheme.border,
        width: 1,
      ),
    );

    return ShadThemeData(
      colorScheme: customScheme,
      primaryButtonTheme: ShadButtonTheme(
        cursor: SystemMouseCursors.click,
        hoverBackgroundColor: customScheme.primary.withValues(alpha: 0.9),
        pressedBackgroundColor: customScheme.primary.withValues(alpha: 0.82),
        decoration: pillNoBorder,
      ),
      secondaryButtonTheme: ShadButtonTheme(
        cursor: SystemMouseCursors.click,
        hoverBackgroundColor: customScheme.accent.withValues(alpha: 0.85),
        pressedBackgroundColor: activeTint,
        decoration: pillNoBorder,
      ),
      destructiveButtonTheme: ShadButtonTheme(
        cursor: SystemMouseCursors.click,
        hoverBackgroundColor: customScheme.destructive.withValues(alpha: 0.9),
        pressedBackgroundColor: customScheme.destructive.withValues(alpha: 0.82),
        decoration: pillNoBorder,
      ),
      outlineButtonTheme: ShadButtonTheme(
        cursor: SystemMouseCursors.click,
        hoverBackgroundColor: hoverTint,
        hoverForegroundColor: customScheme.foreground,
        pressedBackgroundColor: activeTint,
        decoration: pillOutlineBorder,
      ),
      ghostButtonTheme: ShadButtonTheme(
        cursor: SystemMouseCursors.click,
        hoverBackgroundColor: hoverTint,
        hoverForegroundColor: customScheme.foreground,
        pressedBackgroundColor: activeTint,
        decoration: pillNoBorder,
      ),
      linkButtonTheme: ShadButtonTheme(
        cursor: SystemMouseCursors.click,
        decoration: pillNoBorder,
      ),
      selectTheme: ShadSelectTheme(
        decoration: ShadDecoration(
          border: ShadBorder.all(color: customScheme.border, width: 1),
        ),
      ),
      // Note: ShadToastTheme.offset is used as EdgeInsets.symmetric(h,v) padding
      // around the toast — values must be non-negative (not a Transform offset).
      primaryToastTheme: ShadToastTheme(
        alignment: Alignment.bottomCenter,
        offset: const Offset(16, 24),
        duration: const Duration(seconds: 3),
        radius: BorderRadius.circular(12),
        border: ShadBorder.all(color: customScheme.border, width: 1),
        backgroundColor: customScheme.card,
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        shadows: [
          BoxShadow(
            color: Colors.black.withValues(alpha: toastShadowAlpha),
            blurRadius: toastShadowBlur,
            offset: Offset(0, toastShadowOffsetY),
          ),
        ],
        titleStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: customScheme.foreground,
        ),
        descriptionStyle: TextStyle(
          fontSize: 12.5,
          height: 1.35,
          color: customScheme.mutedForeground,
        ),
        constraints: const BoxConstraints(minWidth: 280, maxWidth: 360),
      ),
      textTheme: textTheme,
    );
  }

  /// 构建全圆角风格与统一 Hover/Pressed 态的 Material 主题，供 [ShadApp.materialThemeBuilder] 使用。
  static ThemeData buildMaterialTheme(BuildContext context, ThemeData base) {
    final cs = base.colorScheme;
    final hoverFill = cs.primary.withValues(alpha: 0.10);
    final pressedFill = cs.primary.withValues(alpha: 0.16);
    final overlay = WidgetStateProperty.resolveWith<Color?>((states) {
      if (states.contains(WidgetState.pressed)) return pressedFill;
      if (states.contains(WidgetState.hovered) ||
          states.contains(WidgetState.focused)) {
        return hoverFill;
      }
      return null;
    });

    return base.copyWith(
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          shape: const CircleBorder(),
          hoverColor: hoverFill,
          highlightColor: pressedFill,
        ).copyWith(
          overlayColor: overlay,
          mouseCursor: WidgetStateProperty.resolveWith((states) {
            return states.contains(WidgetState.disabled)
                ? SystemMouseCursors.basic
                : SystemMouseCursors.click;
          }),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: const StadiumBorder(),
        ).copyWith(
          overlayColor: overlay,
          mouseCursor: WidgetStateProperty.resolveWith((states) {
            return states.contains(WidgetState.disabled)
                ? SystemMouseCursors.basic
                : SystemMouseCursors.click;
          }),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: const StadiumBorder(),
        ).copyWith(
          overlayColor: overlay,
          mouseCursor: WidgetStateProperty.resolveWith((states) {
            return states.contains(WidgetState.disabled)
                ? SystemMouseCursors.basic
                : SystemMouseCursors.click;
          }),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          shape: const StadiumBorder(),
        ).copyWith(
          overlayColor: overlay,
          mouseCursor: WidgetStateProperty.resolveWith((states) {
            return states.contains(WidgetState.disabled)
                ? SystemMouseCursors.basic
                : SystemMouseCursors.click;
          }),
        ),
      ),
    );
  }

  static ShadThemeData get lightTheme => getLightTheme();

  static ShadThemeData getLightTheme({ColorScheme? dynamicScheme}) {
    final scheme = ShadColorScheme.fromName(
      'slate',
      brightness: Brightness.light,
    );
    final primaryColor = dynamicScheme?.primary ?? blue600;
    final primaryFgColor = dynamicScheme?.onPrimary ?? Colors.white;
    final ringColor = dynamicScheme?.primary ?? blue600;

    // Use dynamic Material You surface and background colors if available
    final bgColor =
        dynamicScheme?.surfaceContainerLowest ??
        dynamicScheme?.surface ??
        slate50;
    final cardBg =
        dynamicScheme?.surfaceContainerLow ??
        dynamicScheme?.surfaceContainerHighest ??
        Colors.white;
    final borderColor =
        dynamicScheme?.outlineVariant ?? dynamicScheme?.outline ?? slate200;
    final accentBg =
        dynamicScheme?.secondaryContainer ??
        dynamicScheme?.primaryContainer ??
        slate100;
    final accentFg =
        dynamicScheme?.onSecondaryContainer ??
        dynamicScheme?.onPrimaryContainer ??
        slate900;

    final customScheme = scheme.copyWith(
      background: bgColor,
      foreground: dynamicScheme?.onSurface ?? slate900,
      card: cardBg,
      cardForeground: dynamicScheme?.onSurface ?? slate900,
      popover: cardBg,
      popoverForeground: dynamicScheme?.onSurface ?? slate900,
      primary: primaryColor,
      primaryForeground: primaryFgColor,
      secondary: dynamicScheme?.secondary ?? slate100,
      secondaryForeground: dynamicScheme?.onSecondary ?? slate900,
      muted: dynamicScheme?.surfaceContainerHighest ?? slate100,
      mutedForeground: dynamicScheme?.onSurfaceVariant ?? slate500,
      accent: accentBg,
      accentForeground: accentFg,
      border: borderColor,
      input: cardBg,
      ring: ringColor,
    );

    return _buildShadTheme(
      customScheme: customScheme,
      toastShadowAlpha: 0.08,
      toastShadowBlur: 16,
      toastShadowOffsetY: 6,
      textTheme: ShadTextTheme(
        h1: const TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.bold,
          fontFamily: 'SF Pro Display',
          color: slate900,
        ),
        h2: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w600,
          fontFamily: 'SF Pro Display',
          color: slate900,
        ),
        h3: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          fontFamily: 'SF Pro Display',
          color: slate900,
        ),
        h4: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          fontFamily: 'SF Pro Text',
          color: slate900,
        ),
        p: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.normal,
          fontFamily: 'SF Pro Text',
          color: Color(0xFF334155), // slate-700
        ),
        large: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          fontFamily: 'SF Pro Display',
          color: slate900,
        ),
        small: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.normal,
          fontFamily: 'SF Pro Text',
          color: Color(0xFF64748B),
        ),
        muted: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.normal,
          fontFamily: 'SF Pro Text',
          color: Color(0xFF64748B),
        ),
      ),
    );
  }

  static ShadThemeData get darkTheme => getDarkTheme();

  static ShadThemeData getDarkTheme({ColorScheme? dynamicScheme}) {
    final scheme = ShadColorScheme.fromName(
      'slate',
      brightness: Brightness.dark,
    );
    final primaryColor = dynamicScheme?.primary ?? blue500;
    final primaryFgColor = dynamicScheme?.onPrimary ?? slate50;
    final ringColor = dynamicScheme?.primary ?? blue600;

    // Use dynamic Material You surface and background colors if available
    final bgColor =
        dynamicScheme?.surfaceContainerLowest ??
        dynamicScheme?.surface ??
        slate950;
    final cardBg =
        dynamicScheme?.surfaceContainerLow ??
        dynamicScheme?.surfaceContainerHighest ??
        slate900;
    final borderColor =
        dynamicScheme?.outlineVariant ?? dynamicScheme?.outline ?? slate800;
    final accentBg =
        dynamicScheme?.secondaryContainer ??
        dynamicScheme?.primaryContainer ??
        slate800;
    final accentFg =
        dynamicScheme?.onSecondaryContainer ??
        dynamicScheme?.onPrimaryContainer ??
        slate50;

    final customScheme = scheme.copyWith(
      background: bgColor,
      foreground: dynamicScheme?.onSurface ?? slate50,
      card: cardBg,
      cardForeground: dynamicScheme?.onSurface ?? slate50,
      popover: cardBg,
      popoverForeground: dynamicScheme?.onSurface ?? slate50,
      primary: primaryColor,
      primaryForeground: primaryFgColor,
      secondary: dynamicScheme?.secondary ?? slate800,
      secondaryForeground: dynamicScheme?.onSecondary ?? slate200,
      muted: dynamicScheme?.surfaceContainerHighest ?? slate800,
      mutedForeground: dynamicScheme?.onSurfaceVariant ?? slate400,
      accent: accentBg,
      accentForeground: accentFg,
      border: borderColor,
      input: cardBg,
      ring: ringColor,
    );

    return _buildShadTheme(
      customScheme: customScheme,
      toastShadowAlpha: 0.35,
      toastShadowBlur: 18,
      toastShadowOffsetY: 8,
      textTheme: ShadTextTheme(
        h1: const TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.bold,
          fontFamily: 'SF Pro Display',
        ),
        h2: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w600,
          fontFamily: 'SF Pro Display',
        ),
        h3: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          fontFamily: 'SF Pro Display',
        ),
        h4: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          fontFamily: 'SF Pro Text',
        ),
        p: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.normal,
          fontFamily: 'SF Pro Text',
        ),
        large: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          fontFamily: 'SF Pro Display',
        ),
        small: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.normal,
          fontFamily: 'SF Pro Text',
        ),
        muted: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.normal,
          fontFamily: 'SF Pro Text',
        ),
      ),
    );
  }
}
