import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../agent_client/agent_transport.dart';
import '../features/devices/devices_providers.dart';
import '../features/runs/run_providers.dart';
import '../features/runs/state/run_scheduling.dart';
import '../features/settings/settings_providers.dart';
import 'app_providers.dart';
import 'language_provider.dart';

/// Application owner of one [ProviderContainer] and one [AgentTransport].
///
/// The caller prepares preferences, sidecar endpoint, and pairing identity
/// before transferring ownership through [initialize]. This owner outlives
/// routes. Riverpod automatic retries are disabled; the Runs event consumer
/// starts before the connection opens.
class AppBootstrap {
  AppBootstrap._(this.container, this._transport);

  /// Container exposed at the root [UncontrolledProviderScope].
  final ProviderContainer container;
  final AgentTransport _transport;
  bool _disposed = false;

  /// Injects [prefs] and [transport], eagerly starts the Runs projection, and
  /// initiates a connection to [agentUrl].
  ///
  /// Returns after dispatching the connection attempt, not after handshake
  /// success. A synchronous startup failure cleans both resources and rethrows.
  static AppBootstrap initialize({
    required SharedPreferences prefs,
    required AgentTransport transport,
    required String agentUrl,
  }) {
    final container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        languageSettingsProvider.overrideWith(() => LanguageSettings(prefs)),
        agentTransportProvider.overrideWithValue(transport),
        runFrameSchedulerProvider.overrideWithValue((flush) {
          WidgetsBinding.instance.scheduleFrameCallback((_) => flush());
        }),
      ],
    );
    final bootstrap = AppBootstrap._(container, transport);
    try {
      // Install all application-owned consumers before the first handshake.
      container.listen(
        languageSettingsProvider.select((state) => state.locale.languageCode),
        (_, code) => transport.setLocale(code),
        fireImmediately: true,
      );
      container.read(modelCatalogProvider);
      container.read(deviceSessionProvider);
      container.read(securitySettingsProvider);
      container.read(runProjectionProvider.notifier).start();
      transport.connect(url: agentUrl);
      return bootstrap;
    } catch (_) {
      bootstrap.dispose();
      rethrow;
    }
  }

  /// Releases the container/subscriptions before the owned transport.
  ///
  /// Further calls are no-ops. No operation may use the owner afterward.
  /// This does not await asynchronous socket cleanup.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    try {
      container.dispose();
    } finally {
      _transport.dispose();
    }
  }
}

/// Lifecycle host under the root UncontrolledProviderScope.
///
/// Disposes the bootstrap after its application subtree unmounts; route
/// changes never own or dispose this application resource.
class AppRoot extends StatefulWidget {
  const AppRoot({super.key, required this.bootstrap, required this.child});

  /// Application-scoped owner.
  final AppBootstrap bootstrap;

  /// Application subtree.
  final Widget child;

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  @override
  Widget build(BuildContext context) => widget.child;

  @override
  void dispose() {
    widget.bootstrap.dispose();
    super.dispose();
  }
}
