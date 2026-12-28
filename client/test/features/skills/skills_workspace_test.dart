import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/runs/run_page.dart';
import 'package:zora_flutter/features/runs/widgets/thread_list_sidebar.dart';
import 'package:zora_flutter/features/skills/skill_card.dart';
import 'package:zora_flutter/features/skills/skills_page.dart';
import 'package:zora_flutter/ui/widgets/right_sidebar.dart';
import 'package:zora_flutter/theme.dart';
import 'package:zora_flutter/ui/app_shell.dart';

import '../../support/fake_agent_transport.dart';

void main() {
  late FakeAgentTransport transport;

  setUp(() {
    transport = FakeAgentTransport()..connect();
  });
  tearDown(() => transport.dispose());
  testWidgets(
    'desktop skills workspace keeps the media panel local to skills and returns to chat',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 1024);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            agentTransportProvider.overrideWithValue(transport),
            sharedPreferencesProvider.overrideWithValue(
              await SharedPreferences.getInstance(),
            ),
          ],
          child: ShadApp(
            theme: ZoraTheme.lightTheme,
            home: const ZoraAppShell(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('链路追踪'), findsOneWidget);
      final home = tester.getRect(find.byType(RunPage));
      final inspector = tester.getRect(find.byType(RightSidebarHost));
      final palette = ShadTheme.of(
        tester.element(find.byType(RunPage)),
        listen: false,
      ).colorScheme;
      expect(palette.primary, const Color(0xff4b6649));
      expect(palette.muted, const Color(0xffe6eae1));
      await tester.tap(find.text('技能管理'));
      await tester.pumpAndSettle();
      _publishSkills(transport);
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(SkillsPage)), home);
      expect(tester.getRect(find.byType(RightSidebarHost)), inspector);
      expect(
        ShadTheme.of(
          tester.element(find.byType(SkillCard).first),
          listen: false,
        ).colorScheme,
        palette,
      );
      expect(find.text('媒体与附件面板'), findsOneWidget);
      expect(find.text('返回对话后可添加文件'), findsOneWidget);
      expect(tester.getSize(find.byType(ThreadListSidebar)).width, 224);
      final card = tester.getRect(find.byType(SkillCard).first);
      expect(card.left, home.left + 24);
      expect(card.width, (home.width - 2 * 24 - 16) / 2);
      expect(
        tester.getTopLeft(find.text('Zora 自管理')).dx,
        lessThan(tester.getTopLeft(find.text('文件整理')).dx),
      );
      await tester.tap(find.text('返回主页'));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(RunPage)), home);
      await tester.tap(find.text('技能管理'));
      await tester.pumpAndSettle();
      expect(
        transport.commands.where((type) => type == 'skill.list'),
        hasLength(1),
      );
      await tester.tap(find.byKey(const ValueKey('details-file-organizer')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('在对话中使用'));
      await tester.pumpAndSettle();
      expect(find.text('本地智能体技能'), findsNothing);
      expect(find.widgetWithText(InputChip, '文件整理'), findsOneWidget);
      expect(tester.getRect(find.byType(RunPage)), home);
      expect(tester.getRect(find.byType(RightSidebarHost)), inspector);
      expect(find.text('链路追踪'), findsOneWidget);
      expect(transport.eventListens, 1);
      expect(transport.connectionListens, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );
  testWidgets(
    'compact skill detail selects a skill without sending the draft',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(400, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            agentTransportProvider.overrideWithValue(transport),
            sharedPreferencesProvider.overrideWithValue(
              await SharedPreferences.getInstance(),
            ),
          ],
          child: ShadApp(
            theme: ZoraTheme.lightTheme,
            home: const ZoraAppShell(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final field = find.descendant(
        of: find.byType(RunPage),
        matching: find.byType(EditableText),
      );
      await tester.enterText(field, '我的草稿');
      await tester.tap(find.text('技能'));
      await tester.pumpAndSettle();
      _publishSkills(transport);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('details-zora-self-management')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('在对话中使用'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(InputChip, 'Zora 自管理'), findsOneWidget);
      expect(tester.widget<EditableText>(field).controller.text, '我的草稿');
      await tester.tap(find.byTooltip('选择技能'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('文件整理'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(InputChip, '文件整理'), findsOneWidget);
      expect(
        transport.commands.where((type) => type == 'skill.list'),
        hasLength(1),
      );
      expect(transport.lastCreate, isNull);
      expect(transport.eventListens, 1);
      expect(transport.connectionListens, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets(
    'switching accounts retires an open skill detail before ID reuse',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [agentTransportProvider.overrideWithValue(transport)],
          child: ShadApp(theme: ZoraTheme.lightTheme, home: const SkillsPage()),
        ),
      );
      void reply(String type, String id, Map<String, dynamic> data) {
        transport.emit(
          ZoraEvent(
            eventId: id,
            type: type,
            seq: 0,
            source: 'system',
            scope: 'local',
            createdAt: 1,
            payload: {'command_id': id, ...data},
          ),
        );
      }

      void list(String name) =>
          reply('skill.list_response', transport.commandIds['skill.list']!, {
            'skills': [
              {'id': 'same', 'name': name, 'revision': 1, 'enabled': true},
            ],
          });
      list('Account A');
      await tester.pumpAndSettle();
      await tester.tap(find.text('详情'));
      await tester.pump();
      final old = transport.commandIds['skill.detail']!;
      transport.changeRunScope();
      list('Account B');
      reply('skill.response', old, {'instructions': 'private A'});
      await tester.pumpAndSettle();
      expect(find.text('该技能已移除'), findsOneWidget);
      expect(find.text('private A'), findsNothing);
      await tester.tap(find.byTooltip('关闭详情'));
      await tester.pumpAndSettle();
      expect(find.text('Account B'), findsOneWidget);
      await tester.tap(find.text('详情'));
      await tester.pump();
      final current = transport.commandIds['skill.detail']!;
      expect(current, isNot(old));
      reply('skill.response', current, {'instructions': 'current B'});
      await tester.pumpAndSettle();
      expect(find.text('current B'), findsOneWidget);
      expect(transport.eventListens, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

void _publishSkills(FakeAgentTransport transport) {
  transport.emit(
    ZoraEvent(
      eventId: 'workspace-skills',
      type: 'skill.list_response',
      seq: 0,
      createdAt: 0,
      source: 'system',
      scope: 'local',
      payload: {
        'command_id': transport.commandIds['skill.list']!,
        'skills': [
          {
            'id': 'file-organizer',
            'name': 'File Organizer',
            'source': 'builtin',
            'enabled': true,
            'permission_profile': 'none',
          },
          {
            'id': 'zora-self-management',
            'name': 'Zora 自管理',
            'source': 'builtin',
            'enabled': true,
            'permission_profile': 'delete_approval',
          },
        ],
      },
    ),
  );
}
