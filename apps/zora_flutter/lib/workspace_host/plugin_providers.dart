import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../app/app_providers.dart';
import '../app/runtime_events.dart';
import 'plugin_repository.dart';

part 'plugin_providers.g.dart';

/// Each WebView bridge owns a fresh gateway and disposes it on teardown.
/// Only the application transport and its event dispatcher are shared.
@riverpod
PluginRepository Function() pluginRepositoryFactory(Ref ref) {
  final client = ref.watch(agentTransportProvider);
  final runtime = ref.watch(runtimeEventsProvider);
  return () => PluginRepository(client: client, runtime: runtime);
}
