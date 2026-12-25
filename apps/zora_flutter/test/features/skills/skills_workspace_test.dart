import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/runs/run_page.dart';
import 'package:zora_flutter/features/skills/skill_card.dart';
import 'package:zora_flutter/features/skills/skills_page.dart';
import 'package:zora_flutter/ui/widgets/right_sidebar.dart';
import 'package:zora_flutter/theme.dart';
import 'package:zora_flutter/ui/app_shell.dart';

void main() {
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
            agentTransportProvider.overrideWithValue(AgentClient()),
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
      _publishSkills();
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
      expect(tester.getTopLeft(find.byType(SkillCard).first).dx, 305);
      expect(tester.getSize(find.byType(SkillCard).first).width, 331);
      expect(
        tester.getTopLeft(find.text('Zora 自管理')).dx,
        lessThan(tester.getTopLeft(find.text('File Organizer')).dx),
      );
      await tester.tap(find.text('返回主页'));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(RunPage)), home);
      await tester.tap(find.text('技能管理'));
      await tester.pumpAndSettle();
      _publishSkills();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('details-file-organizer')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('在对话中使用'));
      await tester.pumpAndSettle();
      expect(find.text('本地智能体技能'), findsNothing);
      expect(find.widgetWithText(InputChip, 'File Organizer'), findsOneWidget);
      expect(tester.getRect(find.byType(RunPage)), home);
      expect(tester.getRect(find.byType(RightSidebarHost)), inspector);
      expect(find.text('链路追踪'), findsOneWidget);
      expect(tester.takeException(), isNull);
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
            agentTransportProvider.overrideWithValue(AgentClient()),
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
      _publishSkills();
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('details-zora-self-management')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('在对话中使用'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(InputChip, 'Zora 自管理'), findsOneWidget);
      expect(tester.widget<EditableText>(field).controller.text, '我的草稿');
      expect(tester.takeException(), isNull);
    },
  );
}

void _publishSkills() {
  AgentClient().eventController.add(
    ZoraEvent(
      eventId: 'workspace-skills',
      type: 'skill.list_response',
      seq: 0,
      createdAt: 0,
      source: 'system',
      scope: 'local',
      payload: {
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
