// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'theme_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Loads local image colors on demand. Tests can override the decoder per scope.

@ProviderFor(themeImageLoader)
final themeImageLoaderProvider = ThemeImageLoaderProvider._();

/// Loads local image colors on demand. Tests can override the decoder per scope.

final class ThemeImageLoaderProvider
    extends
        $FunctionalProvider<
          ThemeImageLoader,
          ThemeImageLoader,
          ThemeImageLoader
        >
    with $Provider<ThemeImageLoader> {
  /// Loads local image colors on demand. Tests can override the decoder per scope.
  ThemeImageLoaderProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'themeImageLoaderProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$themeImageLoaderHash();

  @$internal
  @override
  $ProviderElement<ThemeImageLoader> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ThemeImageLoader create(Ref ref) {
    return themeImageLoader(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ThemeImageLoader value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ThemeImageLoader>(value),
    );
  }
}

String _$themeImageLoaderHash() => r'e4cabd227f85b219c950ca5c0390f231424226ae';

/// Owns the application theme across routes. Preference changes update the
/// in-memory snapshot immediately and are persisted using the existing keys.

@ProviderFor(ThemeSettingsNotifier)
final themeSettingsProvider = ThemeSettingsNotifierProvider._();

/// Owns the application theme across routes. Preference changes update the
/// in-memory snapshot immediately and are persisted using the existing keys.
final class ThemeSettingsNotifierProvider
    extends $NotifierProvider<ThemeSettingsNotifier, ThemeSettings> {
  /// Owns the application theme across routes. Preference changes update the
  /// in-memory snapshot immediately and are persisted using the existing keys.
  ThemeSettingsNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'themeSettingsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$themeSettingsNotifierHash();

  @$internal
  @override
  ThemeSettingsNotifier create() => ThemeSettingsNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ThemeSettings value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ThemeSettings>(value),
    );
  }
}

String _$themeSettingsNotifierHash() =>
    r'7c1c8f9aade64a8d151c0afa513dd72993bc2ec6';

/// Owns the application theme across routes. Preference changes update the
/// in-memory snapshot immediately and are persisted using the existing keys.

abstract class _$ThemeSettingsNotifier extends $Notifier<ThemeSettings> {
  ThemeSettings build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<ThemeSettings, ThemeSettings>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ThemeSettings, ThemeSettings>,
              ThemeSettings,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
