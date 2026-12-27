import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../agent_client/agent_transport.dart';

part 'app_providers.g.dart';

/// Exposes the initialized application preferences instance.
///
/// The composition root overrides this provider before use. Keep it alive
/// across routes because persistence is application-scoped. Tests override it
/// independently. Reading without an override throws [StateError].
@Riverpod(keepAlive: true)
SharedPreferences sharedPreferences(Ref ref) =>
    throw StateError('SharedPreferences must be injected at bootstrap');

/// Exposes the application-owned transport without opening another connection.
///
/// The bootstrap overrides this provider before the Runs binding starts.
/// Keep it alive across routes; consumers borrow it and must not dispose it.
/// Tests may override it with an independent fake. Reading without an override
/// throws [StateError].
@Riverpod(keepAlive: true)
AgentTransport agentTransport(Ref ref) =>
    throw StateError('AgentTransport must be injected at bootstrap');
