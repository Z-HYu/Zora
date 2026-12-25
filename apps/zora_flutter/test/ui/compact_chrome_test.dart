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

import '../support/fake_agent_transport.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AgentClient().debugReset();
  });

  tearDown(() {
    AgentClient().debugReset();
  });

  Future<void> pumpShell(
    WidgetTester tester,
    Size size, {
    FakeAgentTransport? transport,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          agentTransportProvider.overrideWithValue(transport ?? AgentClient()),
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

  testWidgets('threads and approvals tabs mount feature panes', (tester) async {
    await pumpShell(tester, const Size(390, 844));

    await tester.tap(find.text('会话'));
    await tester.pump();
    expect(find.text('会话历史'), findsOneWidget);

    await tester.tap(find.text('审批'));
    await tester.pump();
    expect(find.textContaining('没有待处理审批'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
    'compact conversation menu targets the thread, never its last run',
    (tester) async {
      final transport = FakeAgentTransport();
      addTearDown(transport.dispose);
      await pumpShell(tester, const Size(390, 844), transport: transport);
      transport.connect();
      transport.emit(
        ZoraEvent(
          eventId: 'list',
          type: 'thread.list_response',
          seq: 0,
          createdAt: 1,
          scope: 'local',
          source: 'system',
          payload: {
            'threads': [
              {
                'id': 'thread',
                'title': 'My chat',
                'latest_run_id': 'last',
                'status': 'completed',
              },
            ],
          },
        ),
      );
      await tester.tap(find.text('会话'));
      await tester.pumpAndSettle();
      expect(find.text('My chat'), findsOneWidget);
      await tester.tap(find.byTooltip('会话操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('重命名会话'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Updated');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(transport.commands, contains('thread.rename:thread:Updated'));
      await tester.tap(find.byTooltip('会话操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除会话'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认删除'));
      await tester.pumpAndSettle();
      expect(transport.commands, contains('delete:thread'));
      expect(find.text('My chat'), findsOneWidget);
      await tester.tap(find.text('My chat'));
      await tester.pump();
      expect(transport.commands, contains('messages:thread:null'));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets('reconnect leaves a deleted chat without sending the draft', (
    tester,
  ) async {
    final transport = FakeAgentTransport();
    addTearDown(transport.dispose);
    await pumpShell(tester, const Size(390, 844), transport: transport);
    // The adapter defers notification to a microtask before the next frame.
    Future<void> renderUpdate() async {
      await tester.pump();
      await tester.pump();
    }

    void reply(String type, Map<String, Object?> payload) {
      transport.emit(
        ZoraEvent(
          eventId: type,
          type: type,
          seq: 0,
          createdAt: 1,
          scope: 'local',
          source: 'system',
          payload: payload,
        ),
      );
    }

    transport.connect();
    reply('thread.list_response', {
      'command_id': transport.lastThreadsCommandId,
      'threads': [
        {'id': 't', 'title': 'Old chat', 'status': 'completed'},
      ],
    });
    await tester.tap(find.text('会话'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Old chat'));
    await tester.pump();
    reply('thread.messages_response', {
      'command_id': transport.lastMessagesCommandId,
      'thread_id': 't',
      'messages': [],
      'has_more': false,
    });
    await renderUpdate();
    await tester.enterText(find.byType(EditableText), 'unsent draft');
    await tester.pump();
    expect(find.byTooltip('发送'), findsOneWidget);
    transport.connect();
    await renderUpdate();
    expect(find.byTooltip('会话尚未就绪'), findsOneWidget);
    expect(find.text('Old chat'), findsOneWidget);
    reply('thread.list_response', {
      'command_id': transport.lastThreadsCommandId,
      'threads': [],
    });
    await renderUpdate();
    expect(find.text('Old chat'), findsNothing);
    expect(find.byTooltip('返回主控台'), findsNothing);
    expect(find.text('unsent draft'), findsOneWidget);
    expect(transport.lastCreate, isNull);
    await tester.tap(find.byTooltip('发送'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(transport.lastCreate?['prompt'], 'unsent draft');
    expect(transport.lastCreate?['threadId'], isNot(anyOf(isNull, 't')));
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
