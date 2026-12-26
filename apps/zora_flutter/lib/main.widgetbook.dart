import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:widgetbook/widgetbook.dart';

import 'agent_client/agent_client.dart';
import 'app/app_providers.dart';
import 'ui/widgets/voice_input.dart';
import 'ui/app_shell.dart';
import 'theme.dart';
import 'ui/components/gallery.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Keep preview interactions from overwriting application preferences.
  SharedPreferences.setPrefix('zora_widgetbook.');
  final prefs = await SharedPreferences.getInstance();
  runApp(
    ProviderScope(
      overrides: [
        agentTransportProvider.overrideWith((ref) {
          final client = AgentClient();
          ref.onDispose(client.dispose);
          return client;
        }),
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const WidgetbookApp(),
    ),
  );
}

class WidgetbookApp extends StatelessWidget {
  const WidgetbookApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Widgetbook(
      directories: [
        WidgetbookComponent(
          name: 'Zora Sage 基础组件',
          useCases: [
            WidgetbookUseCase(
              name: '交互样例',
              builder: (_) => const ZoraComponentGallery(),
            ),
          ],
        ),
        WidgetbookFolder(
          name: 'Widgets',
          children: [
            WidgetbookComponent(
              name: 'Voice Input Controller',
              useCases: [
                WidgetbookUseCase(
                  name: 'Default State',
                  builder: (context) => const Center(
                    child: Padding(
                      padding: EdgeInsets.all(16.0),
                      child: VoiceInputWidget(),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        WidgetbookFolder(
          name: 'App Shell',
          children: [
            WidgetbookComponent(
              name: 'Responsive Shell',
              useCases: [
                WidgetbookUseCase(
                  name: 'Adaptive Layout',
                  builder: (context) => const ZoraAppShell(),
                ),
              ],
            ),
          ],
        ),
      ],
      appBuilder: (context, child) {
        return ShadApp(
          theme: ZoraTheme.lightTheme,
          darkTheme: ZoraTheme.darkTheme,
          materialThemeBuilder: ZoraTheme.buildMaterialTheme,
          themeMode: ThemeMode.light,
          home: child,
        );
      },
    );
  }
}
