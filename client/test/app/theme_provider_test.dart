import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/app/theme_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final colors = (
    light: ColorScheme.fromSeed(seedColor: Colors.blue),
    dark: ColorScheme.fromSeed(
      seedColor: Colors.blue,
      brightness: Brightness.dark,
    ),
  );

  Future<ProviderContainer> create({
    Map<String, Object> initial = const {},
    ThemeImageLoader? load,
  }) async {
    SharedPreferences.setMockInitialValues(initial);
    final prefs = await SharedPreferences.getInstance();
    return ProviderContainer.test(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        if (load != null) themeImageLoaderProvider.overrideWithValue(load),
      ],
    );
  }

  test(
    'fresh installs default to light sage without writing preferences',
    () async {
      final container = await create();
      await container.read(themeSettingsProvider.notifier).restoreImage();
      final theme = container.read(themeSettingsProvider);
      expect(theme.mode, ThemeMode.light);
      expect(theme.useMaterialYou, isFalse);
      expect(theme.image, isNull);
      expect(container.read(sharedPreferencesProvider).getKeys(), isEmpty);
    },
  );

  test(
    'restores legacy images and respects an explicit opt-out on restart',
    () async {
      for (final enabled in [null, false, true]) {
        final container = await create(
          initial: {
            'theme_mode': 'dark',
            'user_image_path': 'wallpaper',
            'use_material_you': ?enabled,
          },
          load: (_) async => colors,
        );
        await container.read(themeSettingsProvider.notifier).restoreImage();
        final theme = container.read(themeSettingsProvider);
        expect(theme.mode, ThemeMode.dark);
        expect(theme.useMaterialYou, enabled ?? true);
        expect(theme.image, (path: 'wallpaper', colors: colors));
        expect(
          container.read(sharedPreferencesProvider).getBool('use_material_you'),
          enabled,
        );
      }
    },
  );

  test(
    'unavailable cached image falls back without deleting preferences',
    () async {
      final container = await create(
        initial: {'user_image_path': 'gone', 'theme_mode': 'dark'},
        load: (_) async => throw StateError('cannot decode'),
      );
      await container.read(themeSettingsProvider.notifier).restoreImage();
      final theme = container.read(themeSettingsProvider);
      expect(theme.mode, ThemeMode.dark);
      expect(theme.useMaterialYou, isTrue);
      expect(theme.image, isNull);
      expect(
        container.read(sharedPreferencesProvider).getString('user_image_path'),
        'gone',
      );
    },
  );

  test('local image colors survive a fresh application container', () async {
    const path = 'web/icons/Icon-192.png';
    final first = await create();
    final controller = first.read(themeSettingsProvider.notifier);
    expect(await controller.selectImage(path), ThemeImageResult.applied);
    controller.toggleMode();
    final image = first.read(themeSettingsProvider).image!;
    expect(image.colors.light.brightness, Brightness.light);
    expect(image.colors.dark.brightness, Brightness.dark);

    final prefs = first.read(sharedPreferencesProvider);
    first.dispose();
    final next = ProviderContainer.test(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    await next.read(themeSettingsProvider.notifier).restoreImage();
    final restored = next.read(themeSettingsProvider);
    expect(restored.image, image);
    expect(restored.mode, ThemeMode.dark);
    expect(restored.useMaterialYou, isTrue);
  });

  test(
    'newest selection wins atomically, preserving a concurrent mode change',
    () async {
      final old = Completer<ThemeColors>();
      final container = await create(
        load: (path) => path == 'old' ? old.future : Future.value(colors),
      );
      final prefs = container.read(sharedPreferencesProvider);
      final controller = container.read(themeSettingsProvider.notifier);
      final changes = <ThemeSettings>[];
      container.listen(themeSettingsProvider, (_, next) => changes.add(next));
      final first = controller.selectImage('old');
      controller.toggleMode();
      expect(await controller.selectImage('new'), ThemeImageResult.applied);
      old.complete(colors);
      expect(await first, ThemeImageResult.superseded);
      expect(changes, hasLength(2));
      expect(changes.last.mode, ThemeMode.dark);
      expect(changes.last.image, (path: 'new', colors: colors));
      expect(changes.last.useMaterialYou, isTrue);
      expect(prefs.getString('user_image_path'), 'new');
      expect(prefs.getString('theme_mode'), 'dark');
      expect(prefs.getBool('use_material_you'), isTrue);
    },
  );

  test('failed selection preserves the last valid image and clear cancels pending work', () async {
    final pending = Completer<ThemeColors>();
    final container = await create(
      load: (path) async => switch (path) {
        'bad' => throw StateError('invalid'),
        'pending' => pending.future,
        _ => colors,
      },
    );
    final controller = container.read(themeSettingsProvider.notifier);
    final prefs = container.read(sharedPreferencesProvider);
    await controller.selectImage('ok');
    final before = container.read(themeSettingsProvider);
    expect(await controller.selectImage('bad'), ThemeImageResult.failed);
    expect(container.read(themeSettingsProvider), same(before));
    expect(prefs.getString('user_image_path'), 'ok');
    final work = controller.selectImage('pending');
    controller.clearImage();
    pending.complete(colors);
    expect(await work, ThemeImageResult.superseded);
    expect(container.read(themeSettingsProvider).image, isNull);
    expect(container.read(themeSettingsProvider).useMaterialYou, isTrue);
    expect(prefs.containsKey('user_image_path'), isFalse);
  });

  test('disabling dynamic color invalidates a pending selection', () async {
    final pending = Completer<ThemeColors>();
    final container = await create(
      initial: {'use_material_you': true},
      load: (_) => pending.future,
    );
    final controller = container.read(themeSettingsProvider.notifier);
    final work = controller.selectImage('waiting');
    controller.setMaterialYou(false);
    pending.complete(colors);
    expect(await work, ThemeImageResult.superseded);
    expect(container.read(themeSettingsProvider).useMaterialYou, isFalse);
    expect(
      container.read(sharedPreferencesProvider).getBool('use_material_you'),
      isFalse,
    );
  });

  test(
    'disposing the scope prevents a late image from being persisted',
    () async {
      final pending = Completer<ThemeColors>();
      final container = await create(load: (_) => pending.future);
      final prefs = container.read(sharedPreferencesProvider);
      final work = container
          .read(themeSettingsProvider.notifier)
          .selectImage('waiting');
      container.dispose();
      pending.complete(colors);
      expect(await work, ThemeImageResult.superseded);
      expect(prefs.getKeys(), isEmpty);
    },
  );
}
