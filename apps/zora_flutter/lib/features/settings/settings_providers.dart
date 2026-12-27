import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:uuid/uuid.dart';
import 'package:zora_flutter/app/language_provider.dart';

import '../../agent_client/models.dart';
import '../../app/app_providers.dart';
import '../../app/runtime_events.dart';
import '../runs/immutable_json.dart';
import '../runs/state/workspace_models.dart';
import 'model_parameters.dart';
import 'settings_repository.dart';

export 'model_parameters.dart';

part 'settings_providers.g.dart';
part 'model_catalog.dart';
part 'model_probe.dart';
part 'security_settings.dart';

/// Borrows the same transport and preference store used during bootstrap.
/// Constructing this gateway never initiates a connection or a subscription.
@Riverpod(keepAlive: true)
SettingsRepository settingsRepository(Ref ref) => SettingsRepository(
  transport: ref.watch(agentTransportProvider),
  preferences: ref.watch(sharedPreferencesProvider),
);

/// Restricts settings consumers to live control frames in this connection.
void _listen(
  Ref ref, {
  required void Function(ZoraEvent event, Map payload) onEvent,
  required void Function(bool connected, Object scope) onConnection,
}) {
  final transport = ref.watch(agentTransportProvider);
  final runtime = ref.watch(runtimeEventsProvider);
  final events = runtime.events.listen((event) {
    if (event.seq != 0 || event.isReplay || event.payload is! Map) return;
    onEvent(event, event.payload as Map);
  });
  final status = runtime.connectionStatus.listen((connected) {
    onConnection(connected, transport.runScope);
  });
  ref.onDispose(events.cancel);
  ref.onDispose(status.cancel);
}

String _errorMessage(Map payload, String fallback) {
  final error = payload['error'];
  if (error is Map) {
    return '${error['code'] ?? 'FAILED'}: ${error['message'] ?? fallback}';
  }
  return (payload['message'] ?? error ?? fallback).toString();
}
