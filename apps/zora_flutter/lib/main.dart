import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'agent_client/agent_client.dart';
import 'theme.dart';
import 'ui/app_shell.dart';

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
    return ShadApp(
      title: 'Zora',
      theme: ZoraTheme.lightTheme,
      darkTheme: ZoraTheme.darkTheme,
      themeMode: ThemeMode.light,
      home: const ZoraAppShell(),
    );
  }
}
