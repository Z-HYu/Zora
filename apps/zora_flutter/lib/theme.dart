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

    final customScheme = scheme.copyWith(
      background: slate50,
      foreground: slate900,
      card: Colors.white,
      cardForeground: slate900,
      popover: Colors.white,
      popoverForeground: slate900,
      primary: primaryColor,
      primaryForeground: primaryFgColor,
      secondary: slate100,
      secondaryForeground: slate900,
      muted: slate100,
      mutedForeground: slate500,
      accent: slate100,
      accentForeground: slate900,
      border: slate200,
      input: Colors.white,
      ring: ringColor,
    );

    return ShadThemeData(
      colorScheme: customScheme,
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

    final customScheme = scheme.copyWith(
      background: slate950,
      foreground: slate50,
      card: slate900,
      cardForeground: slate50,
      popover: slate900,
      popoverForeground: slate50,
      primary: primaryColor,
      primaryForeground: primaryFgColor,
      secondary: slate800,
      secondaryForeground: slate200,
      muted: slate800,
      mutedForeground: slate400,
      accent: slate800,
      accentForeground: slate50,
      border: slate800,
      input: slate900,
      ring: ringColor,
    );

    return ShadThemeData(
      colorScheme: customScheme,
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
