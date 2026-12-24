import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../agent_client/agent_transport.dart';
import 'app_providers.dart';

part 'connection_provider.g.dart';

/// Shares the latest endpoint and phase across routes without opening a socket.
///
/// The transport owns retries and handshakes. This read-only projection owns
/// only its listener and does not consume Runtime events or refresh models.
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
}
