import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/main.dart';
import 'package:zora_flutter/ui/app_shell.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('App shell restores dark mode on the first frame', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'theme_mode': 'dark'});
    final client = AgentClient();
    addTearDown(client.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          agentTransportProvider.overrideWithValue(client),
          sharedPreferencesProvider.overrideWithValue(
            await SharedPreferences.getInstance(),
          ),
        ],
        child: const MyApp(),
      ),
    );
    final shell = tester.element(find.byType(ZoraAppShell));
    expect(Theme.of(shell).brightness, Brightness.dark);
    expect(
      find.textContaining(AgentEndpoint.displayHost(client.serverUrl)),
      findsWidgets,
    );
  });
}
