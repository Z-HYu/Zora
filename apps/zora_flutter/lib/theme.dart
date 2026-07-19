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

    return ShadThemeData(
      colorScheme: customScheme,
      selectTheme: ShadSelectTheme(
        decoration: ShadDecoration(
          border: ShadBorder.all(color: borderColor, width: 1),
        ),
      ),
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

    return ShadThemeData(
      colorScheme: customScheme,
      selectTheme: ShadSelectTheme(
        decoration: ShadDecoration(
          border: ShadBorder.all(color: borderColor, width: 1),
        ),
      ),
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
