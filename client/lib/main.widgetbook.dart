import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:i18n/i18n.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:widgetbook/widgetbook.dart';

import 'agent_client/agent_client.dart';
import 'app/app_providers.dart';
import 'app/language_provider.dart';
import 'theme.dart';
import 'ui/app_shell.dart';
import 'ui/components/gallery.dart';
import 'ui/widgets/voice_input.dart';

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
        languageSettingsProvider.overrideWith(() => LanguageSettings(prefs)),
      ],
      child: const WidgetbookApp(),
    ),
  );
}

class WidgetbookApp extends ConsumerWidget {
  const WidgetbookApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(appStringsProvider);
    final locale = ref.watch(languageSettingsProvider).locale;
    return Widgetbook(
      directories: [
        WidgetbookComponent(
          name: strings.galleryShowcase,
          useCases: [
            WidgetbookUseCase(
              name: strings.galleryInteraction,
              builder: (_) => const ZoraComponentGallery(),
            ),
          ],
        ),
        WidgetbookFolder(
          name: strings.galleryWidgets,
          children: [
            WidgetbookComponent(
              name: strings.galleryVoice,
              useCases: [
                WidgetbookUseCase(
                  name: strings.galleryDefault,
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
          name: strings.galleryShell,
          children: [
            WidgetbookComponent(
              name: strings.galleryResponsive,
              useCases: [
                WidgetbookUseCase(
                  name: strings.galleryAdaptive,
                  builder: (context) => const ZoraAppShell(),
                ),
              ],
            ),
          ],
        ),
      ],
      appBuilder: (context, child) {
        return ShadApp(
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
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
