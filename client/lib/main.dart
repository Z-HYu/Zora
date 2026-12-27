/// Restores application dependencies and mounts the shared theme and shell.
library;

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:i18n/i18n.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'agent_client/agent_client.dart';
import 'app/app_bootstrap.dart';
import 'app/language_provider.dart';
import 'app/theme_provider.dart';
import 'features/devices/devices_repository.dart';
import 'sidecar/agent_sidecar.dart';
import 'theme.dart';
import 'ui/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final storedAgentUrl = prefs.getString(AgentEndpoint.prefsKey);
  var agentUrl = storedAgentUrl ?? AgentEndpoint.defaultUrl();
  if (AgentSidecar.supported) {
    WidgetsBinding.instance.addObserver(AgentSidecar.instance);
    agentUrl = await AgentSidecar.instance.ensureStarted(
      preferredUrl: storedAgentUrl,
    );
  }
  final client = AgentClient();
  await DevicesRepository(client: client, preferences: prefs).restore();
  final bootstrap = AppBootstrap.initialize(
    prefs: prefs,
    transport: client,
    agentUrl: AgentEndpoint.normalize(agentUrl),
  );
  await bootstrap.container.read(themeSettingsProvider.notifier).restoreImage();
  runApp(
    UncontrolledProviderScope(
      container: bootstrap.container,
      child: AppRoot(bootstrap: bootstrap, child: const MyApp()),
    ),
  );
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(themeSettingsProvider);
    final locale = ref.watch(languageSettingsProvider).locale;
    final colors = settings.image?.colors;
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) => ShadApp(
        title: 'Zora',
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: ZoraTheme.getLightTheme(
          dynamicScheme: settings.useMaterialYou
              ? colors?.light ?? lightDynamic
              : null,
        ),
        darkTheme: ZoraTheme.getDarkTheme(
          dynamicScheme: settings.useMaterialYou
              ? colors?.dark ?? darkDynamic
              : null,
        ),
        materialThemeBuilder: ZoraTheme.buildMaterialTheme,
        themeMode: settings.mode,
        home: const ZoraAppShell(),
      ),
    );
  }
}
