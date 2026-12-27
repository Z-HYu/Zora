import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_providers.dart';

part 'theme_provider.g.dart';

/// Both brightness variants are derived from the same image.
typedef ThemeColors = ({ColorScheme light, ColorScheme dark});
typedef ThemeImageLoader = Future<ThemeColors> Function(String path);

/// A path is only published together with its two successfully decoded schemes.
@immutable
final class ThemeSettings {
  const ThemeSettings({
    required this.mode,
    required this.useMaterialYou,
    this.image,
  });

  final ThemeMode mode;
  final bool useMaterialYou;
  final ({String path, ThemeColors colors})? image;
}

/// Superseded selections should not display either a success or error toast.
enum ThemeImageResult { applied, failed, superseded }

/// Loads local image colors on demand. Tests can override the decoder per scope.
@Riverpod(keepAlive: true)
ThemeImageLoader themeImageLoader(Ref ref) => (path) async {
  final file = File(path);
  if (!await file.exists()) throw const FileSystemException('Image not found');
  final image = FileImage(file);
  return (
    light: await ColorScheme.fromImageProvider(
      provider: image,
      brightness: Brightness.light,
    ),
    dark: await ColorScheme.fromImageProvider(
      provider: image,
      brightness: Brightness.dark,
    ),
  );
};

/// Owns the application theme across routes. Preference changes update the
/// in-memory snapshot immediately and are persisted using the existing keys.
@Riverpod(keepAlive: true)
class ThemeSettingsNotifier extends _$ThemeSettingsNotifier {
  static const _modeKey = 'theme_mode';
  static const _imageKey = 'user_image_path';
  static const _enabledKey = 'use_material_you';
  int _generation = 0;

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  ThemeSettings build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    ref.onDispose(() => _generation++);
    final hasImage = prefs.getString(_imageKey)?.isNotEmpty ?? false;
    return ThemeSettings(
      mode: prefs.getString(_modeKey) == 'dark'
          ? ThemeMode.dark
          : ThemeMode.light,
      useMaterialYou: prefs.getBool(_enabledKey) ?? hasImage,
    );
  }

  /// Called before the first frame. An unreadable image leaves the platform
  /// palette or the default theme in effect and preserves the stored path.
  Future<void> restoreImage() async {
    final path = _prefs.getString(_imageKey);
    if (path != null && path.isNotEmpty) {
      await _loadImage(path, restoring: true);
    }
  }

  /// Switches brightness without interrupting in-flight color extraction.
  void toggleMode() {
    final mode = state.mode == ThemeMode.light
        ? ThemeMode.dark
        : ThemeMode.light;
    state = ThemeSettings(
      mode: mode,
      useMaterialYou: state.useMaterialYou,
      image: state.image,
    );
    unawaited(_prefs.setString(_modeKey, mode.name));
  }

  /// Keeps the selected image available when dynamic colors are disabled.
  void setMaterialYou(bool enabled) {
    if (!enabled) _generation++;
    if (state.useMaterialYou == enabled) return;
    state = ThemeSettings(
      mode: state.mode,
      useMaterialYou: enabled,
      image: state.image,
    );
    unawaited(_prefs.setBool(_enabledKey, enabled));
  }

  /// Falls back to platform colors without changing the dynamic color switch.
  void clearImage() {
    _generation++;
    state = ThemeSettings(
      mode: state.mode,
      useMaterialYou: state.useMaterialYou,
    );
    unawaited(_prefs.remove(_imageKey));
  }

  /// Only the latest successful choice may change the palette and enable it.
  Future<ThemeImageResult> selectImage(String path) =>
      _loadImage(path, restoring: false);

  Future<ThemeImageResult> _loadImage(
    String path, {
    required bool restoring,
  }) async {
    final generation = ++_generation;
    final load = ref.read(themeImageLoaderProvider);
    final ThemeColors colors;
    try {
      colors = await load(path);
    } catch (_) {
      return ref.mounted && generation == _generation
          ? ThemeImageResult.failed
          : ThemeImageResult.superseded;
    }
    if (!ref.mounted || generation != _generation) {
      return ThemeImageResult.superseded;
    }
    state = ThemeSettings(
      mode: state.mode,
      useMaterialYou: !restoring || state.useMaterialYou,
      image: (path: path, colors: colors),
    );
    if (!restoring) {
      unawaited(_prefs.setString(_imageKey, path));
      unawaited(_prefs.setBool(_enabledKey, true));
    }
    return ThemeImageResult.applied;
  }
}
