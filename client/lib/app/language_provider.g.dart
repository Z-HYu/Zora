// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'language_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The application root supplies preferences before the first connection.
/// Standalone widget hosts without application storage retain the legacy locale.

@ProviderFor(LanguageSettings)
final languageSettingsProvider = LanguageSettingsProvider._();

/// The application root supplies preferences before the first connection.
/// Standalone widget hosts without application storage retain the legacy locale.
final class LanguageSettingsProvider
    extends $NotifierProvider<LanguageSettings, LanguageState> {
  /// The application root supplies preferences before the first connection.
  /// Standalone widget hosts without application storage retain the legacy locale.
  LanguageSettingsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'languageSettingsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$languageSettingsHash();

  @$internal
  @override
  LanguageSettings create() => LanguageSettings();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(LanguageState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<LanguageState>(value),
    );
  }
}

String _$languageSettingsHash() => r'b2a5d2222bbd6497cf55c9554fc29cced025fbdd';

/// The application root supplies preferences before the first connection.
/// Standalone widget hosts without application storage retain the legacy locale.

abstract class _$LanguageSettings extends $Notifier<LanguageState> {
  LanguageState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<LanguageState, LanguageState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<LanguageState, LanguageState>,
              LanguageState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Provides the same catalog to non-widget presentation logic.

@ProviderFor(appStrings)
final appStringsProvider = AppStringsProvider._();

/// Provides the same catalog to non-widget presentation logic.

final class AppStringsProvider
    extends
        $FunctionalProvider<
          AppLocalizations,
          AppLocalizations,
          AppLocalizations
        >
    with $Provider<AppLocalizations> {
  /// Provides the same catalog to non-widget presentation logic.
  AppStringsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appStringsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appStringsHash();

  @$internal
  @override
  $ProviderElement<AppLocalizations> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AppLocalizations create(Ref ref) {
    return appStrings(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AppLocalizations value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AppLocalizations>(value),
    );
  }
}

String _$appStringsHash() => r'a43e495d461d2e3ce58f9f4e6ab992f377a042cf';
