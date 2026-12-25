import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/agent_client/agent_transport.dart';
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

  group('phone drafts', () {
    late FakeAgentTransport transport;
    const chatA = {'id': 'a', 'title': 'Chat A', 'status': 'completed'};
    const chatB = {'id': 'b', 'title': 'Chat B', 'status': 'completed'};

    Future<void> renderUpdate(WidgetTester tester) async {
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

    Future<void> start(WidgetTester tester) async {
      transport = FakeAgentTransport();
      addTearDown(transport.dispose);
      await pumpShell(tester, const Size(390, 844), transport: transport);
      transport.connect();
      reply('thread.list_response', {
        'command_id': transport.lastThreadsCommandId,
        'threads': [chatA, chatB],
      });
      await renderUpdate(tester);
    }

    Future<void> replyToHistory(WidgetTester tester, String id) async {
      if (transport.messageCommandIds[id] case final commandId?) {
        reply('thread.messages_response', {
          'command_id': commandId,
          'thread_id': id,
          'messages': [],
          'has_more': false,
        });
        await renderUpdate(tester);
      }
    }

    Future<void> open(WidgetTester tester, Map<String, String> chat) async {
      final id = chat['id']!;
      final previous = transport.messageCommandIds[id];
      await tester.tap(find.text('会话'));
      await renderUpdate(tester);
      await tester.tap(find.text(chat['title']!));
      await renderUpdate(tester);
      if (transport.messageCommandIds[id] != previous) {
        await replyToHistory(tester, id);
      }
    }

    Future<void> deleteAWhileOffline(WidgetTester tester) async {
      transport.transition(ConnectionPhase.disconnected);
      await renderUpdate(tester);
      transport.connect();
      await renderUpdate(tester);
      expect(find.byTooltip('会话尚未就绪'), findsOneWidget);
      expect(find.text('Chat A'), findsOneWidget);
      reply('thread.list_response', {
        'command_id': transport.lastThreadsCommandId,
        'threads': [chatB],
      });
      await renderUpdate(tester);
      expect(find.text('Chat A'), findsNothing);
      expect(find.byTooltip('返回主控台'), findsNothing);
    }

    Future<void> runOnB(WidgetTester tester) async {
      for (final (seq, type) in [(1, 'run.started'), (2, 'run.completed')]) {
        transport.emit(
          ZoraEvent(
            eventId: 'r-b-$seq',
            threadId: 'b',
            runId: 'r-b',
            runSeq: 1,
            seq: seq,
            type: type,
            createdAt: seq,
            source: 'agent',
            scope: 'local',
            payload: const {},
          ),
        );
        await renderUpdate(tester);
      }
      // If B was opened, let its history load so the send target is observable.
      await replyToHistory(tester, 'b');
    }

    testWidgets('a recovered draft starts a new chat after a background run', (
      tester,
    ) async {
      await start(tester);
      await open(tester, chatA);
      await tester.enterText(find.byType(EditableText), 'unsent draft');
      await tester.pump();
      expect(find.byTooltip('发送'), findsOneWidget);
      await deleteAWhileOffline(tester);
      expect(find.text('unsent draft'), findsOneWidget);
      await runOnB(tester);
      expect(transport.lastCreate, isNull);
      await tester.tap(find.byTooltip('发送'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(transport.lastCreate?['prompt'], 'unsent draft');
      expect(transport.lastCreate?['threadId'], isNot(anyOf(isNull, 'a', 'b')));
      expect(transport.commands, isNot(contains('messages:b:null')));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('switching conversations restores only their own drafts', (
      tester,
    ) async {
      await start(tester);
      await open(tester, chatA);
      await tester.enterText(find.byType(EditableText), 'draft A');
      await open(tester, chatB);
      expect(find.text('draft A'), findsNothing);
      await tester.enterText(find.byType(EditableText), 'draft B');
      await open(tester, chatA);
      expect(find.text('draft A'), findsOneWidget);
      await open(tester, chatB);
      expect(find.text('draft B'), findsOneWidget);
      await tester.tap(find.byTooltip('发送'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(transport.lastCreate?['threadId'], 'b');
      expect(transport.lastCreate?['prompt'], 'draft B');
      await open(tester, chatA);
      expect(find.text('draft A'), findsOneWidget);
      await open(tester, chatB);
      final editor = tester.widget<EditableText>(find.byType(EditableText));
      expect(editor.controller.text, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('a recovered draft does not replace an earlier new chat', (
      tester,
    ) async {
      await start(tester);
      await tester.enterText(find.byType(EditableText), 'earlier draft');
      await open(tester, chatA);
      expect(find.text('earlier draft'), findsNothing);
      await tester.enterText(find.byType(EditableText), 'draft A');
      await deleteAWhileOffline(tester);
      expect(find.text('draft A'), findsOneWidget);
      await open(tester, chatB);
      expect(find.text('draft A'), findsNothing);
      expect(find.text('earlier draft'), findsNothing);
      await tester.tap(find.text('新对话'));
      await renderUpdate(tester);
      expect(find.text('draft A'), findsOneWidget);
      await tester.tap(find.byTooltip('发送'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(transport.lastCreate?['prompt'], 'draft A');
      await tester.tap(find.text('新对话'));
      await renderUpdate(tester);
      expect(find.text('earlier draft'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('typing on the initial home protects the new chat', (
      tester,
    ) async {
      await start(tester);
      await tester.enterText(find.byType(EditableText), 'new draft');
      await runOnB(tester);
      expect(find.byTooltip('返回主控台'), findsNothing);
      expect(find.text('new draft'), findsOneWidget);
      expect(transport.commands, isNot(contains('messages:b:null')));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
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
