// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'connection_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Shares the latest endpoint and connection phase across all routes.
///
/// Listening never starts an attempt. The application owns the transport
/// and the initial connection. This notifier only disposes its listener.

@ProviderFor(ConnectionNotifier)
final connectionProvider = ConnectionNotifierProvider._();

/// Shares the latest endpoint and connection phase across all routes.
///
/// Listening never starts an attempt. The application owns the transport
/// and the initial connection. This notifier only disposes its listener.
final class ConnectionNotifierProvider
    extends $NotifierProvider<ConnectionNotifier, AgentConnection> {
  /// Shares the latest endpoint and connection phase across all routes.
  ///
  /// Listening never starts an attempt. The application owns the transport
  /// and the initial connection. This notifier only disposes its listener.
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
    r'86952d2d6f0eddf7493ae07cedab53d6a0386da3';

/// Shares the latest endpoint and connection phase across all routes.
///
/// Listening never starts an attempt. The application owns the transport
/// and the initial connection. This notifier only disposes its listener.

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
