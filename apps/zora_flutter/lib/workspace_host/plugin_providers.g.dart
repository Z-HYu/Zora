// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'plugin_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Each WebView bridge owns a fresh gateway and disposes it on teardown.
/// Only the application transport and its event dispatcher are shared.

@ProviderFor(pluginRepositoryFactory)
final pluginRepositoryFactoryProvider = PluginRepositoryFactoryProvider._();

/// Each WebView bridge owns a fresh gateway and disposes it on teardown.
/// Only the application transport and its event dispatcher are shared.

final class PluginRepositoryFactoryProvider
    extends
        $FunctionalProvider<
          PluginRepository Function(),
          PluginRepository Function(),
          PluginRepository Function()
        >
    with $Provider<PluginRepository Function()> {
  /// Each WebView bridge owns a fresh gateway and disposes it on teardown.
  /// Only the application transport and its event dispatcher are shared.
  PluginRepositoryFactoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pluginRepositoryFactoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pluginRepositoryFactoryHash();

  @$internal
  @override
  $ProviderElement<PluginRepository Function()> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  PluginRepository Function() create(Ref ref) {
    return pluginRepositoryFactory(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PluginRepository Function() value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PluginRepository Function()>(value),
    );
  }
}

String _$pluginRepositoryFactoryHash() =>
    r'068f975c9b79071ef9c335f65ec5300b9787a428';
