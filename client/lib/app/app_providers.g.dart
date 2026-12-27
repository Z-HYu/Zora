// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Exposes the initialized application preferences instance.
///
/// The composition root overrides this provider before use. Keep it alive
/// across routes because persistence is application-scoped. Tests override it
/// independently. Reading without an override throws [StateError].

@ProviderFor(sharedPreferences)
final sharedPreferencesProvider = SharedPreferencesProvider._();

/// Exposes the initialized application preferences instance.
///
/// The composition root overrides this provider before use. Keep it alive
/// across routes because persistence is application-scoped. Tests override it
/// independently. Reading without an override throws [StateError].

final class SharedPreferencesProvider
    extends
        $FunctionalProvider<
          SharedPreferences,
          SharedPreferences,
          SharedPreferences
        >
    with $Provider<SharedPreferences> {
  /// Exposes the initialized application preferences instance.
  ///
  /// The composition root overrides this provider before use. Keep it alive
  /// across routes because persistence is application-scoped. Tests override it
  /// independently. Reading without an override throws [StateError].
  SharedPreferencesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sharedPreferencesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$sharedPreferencesHash();

  @$internal
  @override
  $ProviderElement<SharedPreferences> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  SharedPreferences create(Ref ref) {
    return sharedPreferences(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SharedPreferences value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SharedPreferences>(value),
    );
  }
}

String _$sharedPreferencesHash() => r'5d21b0ee1c396578ed01294ca34de429c961f2fa';

/// Exposes the application-owned transport without opening another connection.
///
/// The bootstrap overrides this provider before the Runs binding starts.
/// Keep it alive across routes; consumers borrow it and must not dispose it.
/// Tests may override it with an independent fake. Reading without an override
/// throws [StateError].

@ProviderFor(agentTransport)
final agentTransportProvider = AgentTransportProvider._();

/// Exposes the application-owned transport without opening another connection.
///
/// The bootstrap overrides this provider before the Runs binding starts.
/// Keep it alive across routes; consumers borrow it and must not dispose it.
/// Tests may override it with an independent fake. Reading without an override
/// throws [StateError].

final class AgentTransportProvider
    extends $FunctionalProvider<AgentTransport, AgentTransport, AgentTransport>
    with $Provider<AgentTransport> {
  /// Exposes the application-owned transport without opening another connection.
  ///
  /// The bootstrap overrides this provider before the Runs binding starts.
  /// Keep it alive across routes; consumers borrow it and must not dispose it.
  /// Tests may override it with an independent fake. Reading without an override
  /// throws [StateError].
  AgentTransportProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'agentTransportProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$agentTransportHash();

  @$internal
  @override
  $ProviderElement<AgentTransport> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AgentTransport create(Ref ref) {
    return agentTransport(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AgentTransport value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AgentTransport>(value),
    );
  }
}

String _$agentTransportHash() => r'48496c100c666abdceb6be77721acccfc080f8bf';
