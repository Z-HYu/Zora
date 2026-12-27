import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../agent_client/agent_transport.dart';
import '../agent_client/models.dart';
import 'app_providers.dart';

part 'runtime_events.g.dart';

/// Fans out a single pair of transport subscriptions within one container.
/// Delivery stays synchronous and ordered. There is no replay on subscription:
/// feature owners that need the first response start before the connection.
@Riverpod(keepAlive: true)
RuntimeEvents runtimeEvents(Ref ref) {
  final bus = RuntimeEvents._(ref.watch(agentTransportProvider));
  ref.onDispose(bus._dispose);
  return bus;
}

/// Borrowed decoded frames and connection transitions for feature repositories.
/// Only the root provider can close these streams. A feature cancels just its
/// own listeners. Authorization and sequence validation remain domain-specific.
final class RuntimeEvents {
  RuntimeEvents._(AgentTransport transport) {
    _source = transport.events.listen(_events.add, onError: _events.addError);
    _status = transport.connectionStatus.listen(
      _connections.add,
      onError: _connections.addError,
    );
  }

  final _events = StreamController<ZoraEvent>.broadcast(sync: true);
  final _connections = StreamController<bool>.broadcast(sync: true);
  late final StreamSubscription<ZoraEvent> _source;
  late final StreamSubscription<bool> _status;

  /// Live and replay frames in arrival order, without filtering or retention.
  Stream<ZoraEvent> get events => _events.stream;

  /// Connection and scope transitions. Read the transport for initial state.
  Stream<bool> get connectionStatus => _connections.stream;

  void _dispose() {
    unawaited(_source.cancel());
    unawaited(_status.cancel());
    unawaited(_events.close());
    unawaited(_connections.close());
  }
}
