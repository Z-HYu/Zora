import 'package:flutter/material.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'agent_client/agent_client.dart';
import 'theme.dart';
import 'ui/app_shell.dart';

final themeModeNotifier = ValueNotifier<ThemeMode>(ThemeMode.dark);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize and connect to Bun TS Agent Runtime via Local WebSocket
  AgentClient().connect();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
        return ValueListenableBuilder<ThemeMode>(
          valueListenable: themeModeNotifier,
          builder: (context, themeMode, child) {
            return ShadApp(
              title: 'Zora',
              theme: ZoraTheme.getLightTheme(dynamicScheme: lightDynamic),
              darkTheme: ZoraTheme.getDarkTheme(dynamicScheme: darkDynamic),
              themeMode: themeMode,
              home: const ZoraAppShell(),
            );
          },
        );
      },
    );
  }
}
