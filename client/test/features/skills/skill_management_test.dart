import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:i18n/i18n.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/features/skills/skill_catalog.dart';
import 'package:zora_flutter/features/skills/skill_models.dart';
import 'package:zora_flutter/features/skills/skill_picker.dart';
import 'package:zora_flutter/features/skills/skills_page.dart';
import 'package:zora_flutter/features/skills/skills_repository.dart';
import 'package:zora_flutter/theme.dart';

class _Repository implements SkillsRepository {
  final controller = StreamController<void>.broadcast(sync: true);
  List<SkillData> rows = [];
  void publish(List<SkillData> rows) {
    this.rows = rows;
    controller.add(null);
  }

  @override
  final scope = Object();
  @override
  bool get connected => true;
  final details = <String, Completer<SkillData>>{};
  bool desktop = true;
  SkillData? configured;
  @override
  bool get local => desktop;
  @override
  Stream<void> get changes => controller.stream;
  @override
  Future<SkillData> request(String type, [SkillData payload = const {}]) async {
    if (type == 'skill.list') return {'skills': rows};
    if (type == 'skill.detail') {
      return (details[payload['id']] ??= Completer<SkillData>()).future;
    }
    if (type == 'skill.configure') {
      configured = payload;
      return {};
    }
    throw StateError('版本冲突');
  }
}

SkillData row(String id) => {
  'id': id,
  'name': id,
  'description': '会议纪要',
  'enabled': true,
  'version': '1.0.0',
  'revision': 1,
  'source': 'managed',
};
void main() {
  late _Repository repo;
  late ProviderContainer container;
  setUp(() {
    repo = _Repository();
    container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [skillsRepositoryProvider.overrideWithValue(repo)],
    );
  });
  tearDown(() async {
    container.dispose();
    await repo.controller.close();
  });
  Future<void> mount(WidgetTester tester, Widget child) => tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: child),
  );
  SkillDetailKey key(String id, {String? digest}) =>
      (scope: repo.scope, id: id, revision: 1, digest: digest);

  test('skill labels translate metadata and retain names, reasons and unknown values', () {
    final english = AppLocalizationsEn();
    final chinese = AppLocalizationsZh();
    final user = SkillSummary({...row('file-organizer'), 'name': '我的整理助手'});
    expect(user.displayName(english), '我的整理助手');
    expect(user.displayDescription(english), '会议纪要');
    final builtin = SkillSummary({
      ...row('file-organizer'),
      'source': 'builtin',
    });
    expect(builtin.displayName(chinese), '文件整理');
    expect(builtin.displayName(english), 'File Organizer');
    expect(
      skillPermissionSummary(english, {
        'risk': 'critical',
        'id': 'history',
        'reason': '检查缓存',
      }),
      'Critical risk · history · 检查缓存',
    );
    expect(skillRiskLabel(chinese, 'medium'), '中风险');
    expect(skillStatusLabel(english, 'completed'), 'Completed');
    expect(skillStatusLabel(chinese, 'cancelled'), '已取消');
    expect(skillStatusLabel(chinese, 'unknown_status'), 'unknown_status');
  });

  test('independent detail reads, toggle rollback and removal', () async {
    repo.publish([row('one'), row('two')]);
    final vm = container.read(skillCatalogProvider.notifier);
    await vm.refresh();
    expect(repo.details, isEmpty);
    final first = container.listen(skillDetailProvider(key('one')), (_, _) {});
    final current = container.listen(
      skillDetailProvider(key('two')),
      (_, _) {},
    );
    first.close();
    repo.details['two']!.complete({'instructions': 'current'});
    repo.details['one']!.complete({'instructions': 'late'});
    await Future<void>.delayed(Duration.zero);
    expect(current.read().value?.instructions, 'current');
    final pending = vm.toggleSkill('two', false);
    expect(container.read(skillCatalogProvider).find('two')?.enabled, isFalse);
    await pending;
    expect(container.read(skillCatalogProvider).find('two')?.enabled, isTrue);
    expect(container.read(skillCatalogProvider).error, '版本冲突');
    repo.publish([row('one')]);
    await vm.refresh();
    expect(container.read(skillCatalogProvider).skills.single.id, 'one');
    repo.publish([]);
    await vm.refresh();
    expect(container.read(skillCatalogProvider).skills, isEmpty);
  });

  testWidgets(
    'English skill labels keep imported names and filter on stable IDs',
    (tester) async {
      repo.publish([
        {
          ...row('zora-self-management'),
          'source': 'builtin',
          'name': 'Zora 自管理',
          'permission_profile': 'delete_approval',
        },
        {...row('user-skill'), 'name': '我的笔记', 'enabled': false},
      ]);
      await mount(
        tester,
        ShadApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: ZoraTheme.lightTheme,
          home: const SkillsPage(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Zora Self-Management'), findsOneWidget);
      expect(find.text('Deletion needs approval'), findsOneWidget);
      expect(find.text('我的笔记'), findsOneWidget);
      await tester.tap(find.byTooltip('Filters and more'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(CheckedPopupMenuItem<String>, 'Disabled'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Zora Self-Management'), findsNothing);
      expect(find.text('我的笔记'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('desktop page and narrow read-only control', (tester) async {
    await tester.runAsync(() async {
      repo.publish([row('notes')]);
      repo.details['notes'] = Completer<SkillData>()
        ..complete({'instructions': 'Only use pasted notes'});
      await Future<void>.delayed(Duration.zero);
    });
    await mount(
      tester,
      ShadApp(theme: ZoraTheme.lightTheme, home: const SkillsPage()),
    );
    await tester.pumpAndSettle();
    expect(find.text('导入技能'), findsOneWidget);
    expect(find.text('本地智能体技能'), findsOneWidget);
    expect(container.read(skillDetailProvider(key('notes')).exists), isFalse);
    await tester.tap(find.text('详情'));
    await tester.pumpAndSettle();
    expect(
      container.read(skillDetailProvider(key('notes'))).value?.instructions,
      'Only use pasted notes',
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is SelectableText && w.data == 'Only use pasted notes',
      ),
      findsOneWidget,
    );
    final switches = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(ShadSwitch),
    );
    expect(switches, findsNWidgets(2));
    await tester.tap(switches.last);
    await tester.pumpAndSettle();
    expect(repo.configured, {'id': 'notes', 'revision': 1, 'auto': true});
    await tester.tap(find.byTooltip('关闭详情'));
    await tester.pumpAndSettle();
    repo.desktop = false;
    await tester.binding.setSurfaceSize(const Size(340, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    repo.publish([row('notes')]);
    await tester.pumpAndSettle();
    expect(find.text('导入技能'), findsNothing);
    expect(find.byType(ShadSwitch), findsNothing);
    await tester.tap(find.text('详情'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('请在运行 Zora 的桌面端管理技能。'),
      ),
      findsOneWidget,
    );
    expect(find.byType(ShadSwitch), findsNothing);
    expect(find.text('在对话中使用'), findsNothing);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'detail shows triggers, copies raw instructions and selects the skill',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(920, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      String? clipboard;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = call.arguments['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      const source =
          '# File Organizer\n\n1. **Infer Target Directory** from the list.\n2. Return a plan.\n';
      const id = 'file-organizer';
      repo.publish([
        {
          ...row(id),
          'name': 'File Organizer',
          'source': 'builtin',
          'auto': true,
        },
      ]);
      repo.details[id] = Completer<SkillData>()
        ..complete({
          'instructions': source,
          'triggers': ['organize files', '整理文件'],
        });
      SkillChoice? chosen;
      await mount(
        tester,
        ShadApp(
          theme: ZoraTheme.lightTheme,
          home: SkillsPage(onUseSkill: (choice) => chosen = choice),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('详情'));
      await tester.pumpAndSettle();
      expect(
        tester
            .getSize(
              find
                  .descendant(
                    of: find.byType(Dialog),
                    matching: find.byType(Material),
                  )
                  .first,
            )
            .width,
        600,
      );
      expect(find.text('内置技能 · 已开启自动匹配'), findsOneWidget);
      expect(find.text('整理文件'), findsOneWidget);
      expect(find.text('organize files'), findsOneWidget);
      expect(find.text('# File Organizer'), findsOneWidget);
      expect(
        find.text('Infer Target Directory from the list.', findRichText: true),
        findsOneWidget,
      );
      final switches = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(ShadSwitch),
      );
      expect(switches, findsNWidgets(2));
      await tester.tap(switches.last);
      await tester.pumpAndSettle();
      expect(repo.configured, {'id': id, 'revision': 1, 'auto': false});
      await tester.tap(find.text('复制指令'));
      await tester.pump();
      expect(clipboard, source);
      expect(find.text('已复制'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1300));
      expect(find.text('复制指令'), findsOneWidget);
      await tester.tap(find.text('在对话中使用'));
      await tester.pumpAndSettle();
      expect(chosen?.payload, {'mode': 'explicit', 'id': id});
      expect(container.read(skillDetailProvider(key(id)).exists), isFalse);
      expect(find.byType(Dialog), findsNothing);
    },
  );

  testWidgets(
    'narrow dark detail scrolls to versions and protects disabled skills',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(340, 580));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      repo.publish([
        {
          ...row('notes'),
          'enabled': false,
          'digest': 'current',
          'name': '本地技能' * 9,
        },
      ]);
      repo.details['notes'] = Completer<SkillData>()
        ..complete({
          'instructions': '# Notes\n${'- 用于测试的很长的一段说明。\n' * 25}',
          'tools': ['zora.status'],
          'permissions': [
            {'id': 'history', 'risk': 'low', 'reason': '查看状态'},
          ],
          'history': [
            {
              'created_at': 1000,
              'version': '1.0.0',
              'selection': 'explicit',
              'status': 'completed',
            },
          ],
          'versions': [
            {'version': '1.0.0', 'digest': 'current'},
            {'version': '0.1', 'digest': 'previous'},
          ],
        });
      await mount(
        tester,
        ShadApp(
          theme: ZoraTheme.darkTheme,
          home: SkillsPage(onUseSkill: (_) => fail('Disabled skill selected')),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('详情'));
      await tester.pumpAndSettle();
      expect(find.text('自动匹配'), findsOneWidget);
      final use = find.widgetWithText(FilledButton, '在对话中使用');
      expect(tester.widget<FilledButton>(use).onPressed, isNull);
      final button = tester.getRect(use);
      await tester.tap(find.text('工具与权限'));
      await tester.pumpAndSettle();
      expect(find.textContaining('低风险 · history · 查看状态'), findsOneWidget);
      await tester.ensureVisible(find.text('最近使用'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('最近使用'));
      await tester.pumpAndSettle();
      expect(find.textContaining('手动 · 已完成'), findsOneWidget);
      await tester.ensureVisible(find.text('版本记录'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('版本记录'));
      await tester.pumpAndSettle();
      expect(find.text('回滚'), findsOneWidget);
      expect(find.text('卸载技能'), findsOneWidget);
      expect(tester.getRect(use), button);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      expect(
        container.read(
          skillDetailProvider(key('notes', digest: 'current')).exists,
        ),
        isFalse,
      );
    },
  );

  testWidgets(
    'Stitch grid, approval labels, filtering, toggle failure and close',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(726, 550));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var closed = false;
      repo.publish([
        {
          ...row('zora-self-management'),
          'name': 'Zora 自管理',
          'permission_profile': 'delete_approval',
        },
        {
          ...row('file-organizer'),
          'name': 'File Organizer',
          'permission_profile': 'none',
        },
        {...row('shell-ops'), 'enabled': false, 'permission_profile': 'high'},
      ]);
      await mount(
        tester,
        ShadApp(
          theme: ZoraTheme.lightTheme,
          home: SkillsPage(onClose: () => closed = true),
        ),
      );
      await tester.pumpAndSettle();
      final first = find.text('Zora 自管理');
      final second = find.text('File Organizer');
      expect(tester.getTopLeft(first).dy, tester.getTopLeft(second).dy);
      expect(tester.getTopLeft(second).dx - tester.getTopLeft(first).dx, 347);
      expect(find.text('删除需审批'), findsOneWidget);
      expect(find.text('无需敏感权限'), findsOneWidget);
      expect(find.text('高风险需审批'), findsOneWidget);
      expect(find.byType(ShadSwitch), findsNWidgets(3));
      await tester.tap(find.byKey(const ValueKey('toggle-shell-ops')));
      await tester.pumpAndSettle();
      expect(find.text('版本冲突'), findsOneWidget);
      expect(container.read(skillCatalogProvider).skills.last.enabled, isFalse);
      await tester.tap(find.byTooltip('关闭提示'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('筛选与更多操作'));
      await tester.pumpAndSettle();
      expect(find.text('刷新技能'), findsOneWidget);
      expect(find.text('预览触发词'), findsOneWidget);
      await tester.tap(find.widgetWithText(CheckedPopupMenuItem<String>, '停用'));
      await tester.pumpAndSettle();
      expect(first, findsNothing);
      expect(find.text('shell-ops'), findsOneWidget);
      await tester.tap(find.text('返回主页'));
      expect(closed, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'small dark window stacks cards and keeps long names readable in details',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(340, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final name = '很长的技能名称' * 6;
      repo.publish([
        {
          ...row('one'),
          'name': name,
          'description': '历史对话与权限说明' * 18,
          'issue': '缺少工具',
        },
        row('two'),
      ]);
      await mount(
        tester,
        ShadApp(
          theme: ZoraTheme.darkTheme,
          home: SkillsPage(onClose: () {}),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('two')).dy,
        greaterThan(tester.getTopLeft(find.text(name)).dy),
      );
      expect(find.text('技能异常'), findsOneWidget);
      expect(find.text('返回主页'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'picker searches by description and returns an explicit selection',
    (tester) async {
      repo.publish([
        row('notes'),
        {...row('other'), 'description': '其他'},
      ]);
      SkillChoice? picked;
      await mount(
        tester,
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  picked = await showDialog<SkillChoice>(
                    context: context,
                    builder: (_) => const SkillPicker(),
                  );
                },
                child: const Text('选择'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('选择'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '纪要');
      await tester.pumpAndSettle();
      expect(find.text('other'), findsNothing);
      await tester.tap(find.text('notes'));
      await tester.pumpAndSettle();
      expect(picked?.payload, {'mode': 'explicit', 'id': 'notes'});
    },
  );
}
