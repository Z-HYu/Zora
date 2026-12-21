import 'package:flutter/material.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'ui/widgets/voice_input.dart';
import 'ui/app_shell.dart';
import 'theme.dart';
import 'ui/components/gallery.dart';

void main() {
  runApp(const WidgetbookApp());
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
