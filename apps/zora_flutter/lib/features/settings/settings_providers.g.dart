// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'settings_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Reduces the Runtime's complete model lists. Install before connecting.
/// The workspace coordinator alone requests a list on each connection.

@ProviderFor(ModelCatalog)
final modelCatalogProvider = ModelCatalogProvider._();

/// Reduces the Runtime's complete model lists. Install before connecting.
/// The workspace coordinator alone requests a list on each connection.
final class ModelCatalogProvider
    extends $NotifierProvider<ModelCatalog, ModelCatalogState> {
  /// Reduces the Runtime's complete model lists. Install before connecting.
  /// The workspace coordinator alone requests a list on each connection.
  ModelCatalogProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'modelCatalogProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$modelCatalogHash();

  @$internal
  @override
  ModelCatalog create() => ModelCatalog();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ModelCatalogState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ModelCatalogState>(value),
    );
  }
}

String _$modelCatalogHash() => r'e0ab8a936c3bdc58bd35d91f7183b5bdfb65f6e0';

/// Reduces the Runtime's complete model lists. Install before connecting.
/// The workspace coordinator alone requests a list on each connection.

abstract class _$ModelCatalog extends $Notifier<ModelCatalogState> {
  ModelCatalogState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<ModelCatalogState, ModelCatalogState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ModelCatalogState, ModelCatalogState>,
              ModelCatalogState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// A probe is valid only for the form revision and socket that requested it.
/// Closing the form retires its IDs. The Runtime validates the probe on save.

@ProviderFor(ModelProbe)
final modelProbeProvider = ModelProbeProvider._();

/// A probe is valid only for the form revision and socket that requested it.
/// Closing the form retires its IDs. The Runtime validates the probe on save.
final class ModelProbeProvider
    extends $NotifierProvider<ModelProbe, ModelProbeState> {
  /// A probe is valid only for the form revision and socket that requested it.
  /// Closing the form retires its IDs. The Runtime validates the probe on save.
  ModelProbeProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'modelProbeProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$modelProbeHash();

  @$internal
  @override
  ModelProbe create() => ModelProbe();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ModelProbeState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ModelProbeState>(value),
    );
  }
}

String _$modelProbeHash() => r'70aa0858507bdc87fabe359429a8d3ee339ec42c';

/// A probe is valid only for the form revision and socket that requested it.
/// Closing the form retires its IDs. The Runtime validates the probe on save.

abstract class _$ModelProbe extends $Notifier<ModelProbeState> {
  ModelProbeState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<ModelProbeState, ModelProbeState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ModelProbeState, ModelProbeState>,
              ModelProbeState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Tracks confirmed security state across routes. Writes and audit exports
/// always require a user action and are never resent after disconnection.

@ProviderFor(SecuritySettings)
final securitySettingsProvider = SecuritySettingsProvider._();

/// Tracks confirmed security state across routes. Writes and audit exports
/// always require a user action and are never resent after disconnection.
final class SecuritySettingsProvider
    extends $NotifierProvider<SecuritySettings, SecurityState> {
  /// Tracks confirmed security state across routes. Writes and audit exports
  /// always require a user action and are never resent after disconnection.
  SecuritySettingsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'securitySettingsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$securitySettingsHash();

  @$internal
  @override
  SecuritySettings create() => SecuritySettings();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SecurityState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SecurityState>(value),
    );
  }
}

String _$securitySettingsHash() => r'74130ecdb5646407884b72dae1c2b5adb90ea7fc';

/// Tracks confirmed security state across routes. Writes and audit exports
/// always require a user action and are never resent after disconnection.

abstract class _$SecuritySettings extends $Notifier<SecurityState> {
  SecurityState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<SecurityState, SecurityState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SecurityState, SecurityState>,
              SecurityState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Borrows the same transport and preference store used during bootstrap.
/// Constructing this gateway never initiates a connection or a subscription.

@ProviderFor(settingsRepository)
final settingsRepositoryProvider = SettingsRepositoryProvider._();

/// Borrows the same transport and preference store used during bootstrap.
/// Constructing this gateway never initiates a connection or a subscription.

final class SettingsRepositoryProvider
    extends
        $FunctionalProvider<
          SettingsRepository,
          SettingsRepository,
          SettingsRepository
        >
    with $Provider<SettingsRepository> {
  /// Borrows the same transport and preference store used during bootstrap.
  /// Constructing this gateway never initiates a connection or a subscription.
  SettingsRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'settingsRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$settingsRepositoryHash();

  @$internal
  @override
  $ProviderElement<SettingsRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  SettingsRepository create(Ref ref) {
    return settingsRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SettingsRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SettingsRepository>(value),
    );
  }
}

String _$settingsRepositoryHash() =>
    r'060c5d1db857ce8eb8d72f5fe6380b0144ec9c4c';
