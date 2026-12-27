import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/agent_client/agent_endpoint.dart';
import 'package:zora_flutter/agent_client/agent_transport.dart';
import 'package:zora_flutter/app/app_bootstrap.dart';
import 'package:zora_flutter/features/settings/settings_page.dart';
import 'package:zora_flutter/theme.dart';
import 'package:zora_flutter/ui/components/fields.dart';
import 'package:zora_flutter/ui/widgets/connection_status_label.dart';
import 'package:zora_flutter/ui/widgets/top_header.dart';

import '../support/fake_agent_transport.dart';

void main() {
  testWidgets('headers and settings share manual retry and endpoint changes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final fake = FakeAgentTransport();
    final boot = AppBootstrap.initialize(
      prefs: prefs,
      transport: fake,
      agentUrl: 'ws://first:8080',
    );
    addTearDown(boot.dispose);
    tester.view.physicalSize = const Size(1100, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: boot.container,
        child: ShadApp(
          theme: ZoraTheme.lightTheme,
          home: Scaffold(
            body: Column(
              children: [
                TopHeader(
                  approvalsCount: 0,
                  isRightSidebarOpen: false,
                  onToggleRightSidebar: () {},
                ),
                const ConnectionStatusLabel(),
                const Expanded(child: SettingsPage()),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    void expectStatus(String phase, String host) {
      expect(find.text('Zora Desktop · $phase ($host)'), findsOneWidget);
      expect(find.text('$phase · $host'), findsNWidgets(2));
    }

    final retry = find.byTooltip('重新连接');
    expectStatus('已连接', 'first');
    expect(retry, findsNothing);
    expect(fake.snapshotListens, 1);
    expect(fake.connectCalls, 1);
    fake.commands.clear();
    fake.deferHandshake = true;
    final field = find.descendant(
      of: find.byType(ZoraField).first,
      matching: find.byType(EditableText),
    );
    await tester.enterText(field, 'second:9000');
    await tester.tap(find.text('应用并重连'));
    await tester.pumpAndSettle();
    expect(fake.connectCalls, 2);
    expect(prefs.getString(AgentEndpoint.prefsKey), 'ws://second:9000');
    expectStatus('连接中', 'second');
    expect(find.textContaining('已连接'), findsNothing);
    expect(fake.commands, isEmpty);
    expect(retry, findsNothing);
    for (var i = 0; i < 3; i++) {
      fake.transition(ConnectionPhase.disconnected);
      await tester.pump();
      await tester.pump(const Duration(seconds: 10));
      expectStatus('未连接', 'second');
      expect(retry, findsNWidgets(3));
      expect(fake.connectCalls, 2 + i);
      await tester.tap(retry.at(i));
      await tester.tap(retry.at(i));
      await tester.pump();
      expect(fake.connectCalls, 3 + i);
      expectStatus('连接中', 'second');
      expect(retry, findsNothing);
      expect(fake.commands, isEmpty);
    }
    fake.transition(ConnectionPhase.connected);
    await tester.pump();
    expectStatus('已连接', 'second');
    expect(retry, findsNothing);
    expect(fake.commands, ['threads', 'approvals', 'models']);
    fake.transition(ConnectionPhase.disconnected);
    await tester.pump();
    expectStatus('未连接', 'second');
    await tester.enterText(field, 'draft:9002');
    fake.connect(url: 'ws://third:9001');
    await tester.pump();
    expectStatus('连接中', 'third');
    expect(tester.widget<EditableText>(field).controller.text, 'draft:9002');
    await tester.tap(find.text('安全与隐私'));
    await tester.pump();
    fake.commands.clear();
    fake.transition(ConnectionPhase.connected);
    await tester.pump();
    expect(
      fake.commands,
      unorderedEquals(['security', 'threads', 'approvals', 'models']),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    expect(fake.snapshotListens, 1);
    expect(fake.disposeCalls, 0);
  });
}
