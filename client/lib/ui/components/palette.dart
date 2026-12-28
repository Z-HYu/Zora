import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme.dart';

enum ZoraTone { neutral, success, warning, danger, info }

/// Shared surface and status colors for the Sage controls.
class ZoraPalette {
  ZoraPalette._(this.colors, this.dark);
  final ShadColorScheme colors;
  final bool dark;
  static const duration = Duration(milliseconds: 150);
  static const disabledOpacity = .45;
  static const mono = TextStyle(
    fontFamily: 'JetBrains Mono',
    fontFamilyFallback: ['SF Mono', 'Menlo', 'monospace'],
    fontSize: 10,
    height: 1.5,
    fontWeight: FontWeight.w400,
  );
  static const label = TextStyle(
    fontFamily: 'PingFang SC',
    fontFamilyFallback: ['Microsoft YaHei', 'Inter'],
    fontSize: 13,
    height: 1.5,
    fontWeight: FontWeight.w500,
  );

  factory ZoraPalette.of(BuildContext context) {
    final theme =
        ShadTheme.maybeOf(context) ??
        (Theme.of(context).brightness == Brightness.dark
            ? ZoraTheme.darkTheme
            : ZoraTheme.lightTheme);
    return ZoraPalette._(
      theme.colorScheme,
      theme.brightness == Brightness.dark,
    );
  }

  bool get _sage => !dark && colors.primary == const Color(0xff4b6649);
  Color get low => dark ? colors.muted : colors.secondary;
  Color get container => _sage ? const Color(0xffe7ece2) : colors.muted;
  Color get selectedFill => dark && colors.accent == low
      ? Color.alphaBlend(colors.primary.withValues(alpha: .35), low)
      : colors.accent;
  Color get controlOutline => dark
      ? Color.lerp(colors.border, colors.mutedForeground, .65)!
      : colors.border;
  Color get hover => _sage
      ? const Color(0xff3e553c)
      : Color.lerp(colors.primary, colors.foreground, .15)!;

  ({Color fill, Color ink}) tone(ZoraTone tone) => switch (tone) {
    ZoraTone.neutral => (fill: low, ink: colors.mutedForeground),
    ZoraTone.success =>
      dark
          ? (fill: const Color(0xff1e4031), ink: const Color(0xffabdfb9))
          : (
              fill: colors.accent,
              ink: _sage ? colors.primary : colors.accentForeground,
            ),
    ZoraTone.warning =>
      dark
          ? (fill: const Color(0xff493317), ink: const Color(0xffffdc97))
          : (fill: const Color(0xfffef3c7), ink: const Color(0xff92400e)),
    ZoraTone.danger =>
      dark
          ? (fill: const Color(0xff542321), ink: const Color(0xffffdad6))
          : (fill: const Color(0xfff9dedc), ink: const Color(0xff8c1d18)),
    ZoraTone.info =>
      dark
          ? (fill: const Color(0xff153b53), ink: const Color(0xffbae6fd))
          : (fill: const Color(0xffe0f2fe), ink: const Color(0xff075985)),
  };
}
