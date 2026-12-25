// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'connection_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Shares the latest endpoint and phase across routes without opening a socket.
///
/// The transport owns retries and handshakes. This read-only projection owns
/// only its listener and does not consume Runtime events or refresh models.

@ProviderFor(ConnectionNotifier)
final connectionProvider = ConnectionNotifierProvider._();

/// Shares the latest endpoint and phase across routes without opening a socket.
///
/// The transport owns retries and handshakes. This read-only projection owns
/// only its listener and does not consume Runtime events or refresh models.
final class ConnectionNotifierProvider
    extends $NotifierProvider<ConnectionNotifier, AgentConnection> {
  /// Shares the latest endpoint and phase across routes without opening a socket.
  ///
  /// The transport owns retries and handshakes. This read-only projection owns
  /// only its listener and does not consume Runtime events or refresh models.
  ConnectionNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'connectionProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$connectionNotifierHash();

  @$internal
  @override
  ConnectionNotifier create() => ConnectionNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AgentConnection value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AgentConnection>(value),
    );
  }
}

String _$connectionNotifierHash() =>
    r'c39657075c62f08b0c6e37ecf472dac1cbdeef0c';

/// Shares the latest endpoint and phase across routes without opening a socket.
///
/// The transport owns retries and handshakes. This read-only projection owns
/// only its listener and does not consume Runtime events or refresh models.

abstract class _$ConnectionNotifier extends $Notifier<AgentConnection> {
  AgentConnection build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AgentConnection, AgentConnection>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AgentConnection, AgentConnection>,
              AgentConnection,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
