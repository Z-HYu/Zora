import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/theme.dart';
import 'package:zora_flutter/ui/app_shell.dart';
import 'package:zora_flutter/ui/shell_layout.dart';
import 'package:zora_flutter/ui/widgets/left_navigation_rail.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AgentClient.autoReconnect = false;
    AgentClient().debugReset();
  });

  tearDown(() {
    AgentClient().debugReset();
    AgentClient.autoReconnect = true;
  });

  Future<void> pumpShell(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          agentTransportProvider.overrideWithValue(AgentClient()),
          sharedPreferencesProvider.overrideWithValue(
            await SharedPreferences.getInstance(),
          ),
        ],
        child: ShadApp(
          theme: ZoraTheme.lightTheme,
          darkTheme: ZoraTheme.darkTheme,
          home: const ZoraAppShell(),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('phone size shows bottom Control tabs', (tester) async {
    await pumpShell(tester, const Size(390, 844));

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(LeftNavigationRail), findsNothing);
    expect(find.text('助手'), findsOneWidget);
    expect(find.text('会话'), findsOneWidget);
    expect(find.text('审批'), findsOneWidget);
    expect(find.text('技能'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('设置'),
      ),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('settings tab exposes Agent URL field', (tester) async {
    await pumpShell(tester, const Size(390, 844));

    expect(find.text('Agent Runtime 地址'), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('设置'),
      ),
    );
    await tester.pump();

    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      CompactTab.settings.index,
    );
    expect(find.text('Agent Runtime 地址'), findsOneWidget);
    expect(find.text('应用并重连'), findsOneWidget);
    expect(find.text('常规'), findsOneWidget);
    expect(find.text('安全'), findsOneWidget);

    await tester.tap(find.text('安全'));
    await tester.pump();
    expect(find.text('全局 Kill Switch'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('runs and approvals tabs mount feature panes', (tester) async {
    await pumpShell(tester, const Size(390, 844));

    await tester.tap(find.text('会话'));
    await tester.pump();
    expect(find.text('项目 / 运行历史'), findsOneWidget);

    await tester.tap(find.text('审批'));
    await tester.pump();
    expect(find.textContaining('没有待处理审批'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('keyboard open hides the bottom nav', (tester) async {
    await pumpShell(tester, const Size(390, 844));
    expect(find.byType(NavigationBar), findsOneWidget);

    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pump();
    expect(find.byType(NavigationBar), findsNothing);

    tester.view.resetViewInsets();
    await tester.pump();
    expect(find.byType(NavigationBar), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('desktop size keeps the rail and skips bottom tabs', (
    tester,
  ) async {
    await pumpShell(tester, const Size(1280, 800));

    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byType(LeftNavigationRail), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
