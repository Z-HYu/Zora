import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../agent_client/agent_transport.dart';
import 'app_providers.dart';

part 'connection_provider.g.dart';

/// Shares the latest endpoint and connection phase across all routes.
///
/// Listening never starts an attempt. The application owns the transport
/// and the initial connection. This notifier only disposes its listener.
@Riverpod(keepAlive: true)
class ConnectionNotifier extends _$ConnectionNotifier {
  @override
  AgentConnection build() {
    final transport = ref.watch(agentTransportProvider);
    final subscription = transport.connectionChanges.listen((_) {
      // A queued transition may already have been superseded by a new URL.
      state = transport.connection;
    });
    ref.onDispose(subscription.cancel);
    return transport.connection;
  }

  /// Requests one user-initiated attempt at the selected endpoint. Check the
  /// live phase because a second tap may precede the next stream notification.
  void reconnect() {
    final transport = ref.read(agentTransportProvider);
    if (transport.connection.phase != ConnectionPhase.disconnected) return;
    transport.connect();
  }
}
