import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/features/skills/skill_models.dart';
import 'package:zora_flutter/features/skills/skill_picker.dart';
import 'package:zora_flutter/features/skills/skills_page.dart';
import 'package:zora_flutter/features/skills/skills_repository.dart';
import 'package:zora_flutter/features/skills/skills_view_model.dart';
import 'package:zora_flutter/theme.dart';

class _Repository extends SkillsRepository {
  final controller = StreamController<List<dynamic>>.broadcast(sync: true);
  final details = <String, Completer<SkillData>>{};
  bool desktop = true;
  SkillData? configured;
  @override
  bool get local => desktop;
  @override
  Stream<List<dynamic>> get skillsStream => controller.stream;
  @override
  void fetchSkills() {}
  @override
  Future<SkillData> request(String type, [SkillData payload = const {}]) async {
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
  late SkillsViewModel vm;
  setUp(() {
    repo = _Repository();
    vm = SkillsViewModel(repository: repo);
  });
  tearDown(() async {
    vm.dispose();
    await repo.controller.close();
  });
  test(
    'stale detail, rollback of failed toggle and removal of selection',
    () async {
      repo.controller.add([row('one'), row('two')]);
      expect(repo.details, isEmpty);
      vm.selectSkill('one');
      vm.selectSkill('two');
      repo.details['two']!.complete({'instructions': 'current'});
      repo.details['one']!.complete({'instructions': 'late'});
      await Future<void>.delayed(Duration.zero);
      expect(vm.detail?.instructions, 'current');
      await vm.toggleSkill('two', false);
      expect(vm.selected?.enabled, isTrue);
      expect(vm.error, '版本冲突');
      repo.controller.add([row('one')]);
      expect(vm.selectedSkillId, 'one');
      repo.controller.add([]);
      expect(vm.selectedSkillId, isNull);
      expect(vm.detail, isNull);
    },
  );
  testWidgets('desktop page and narrow read-only control', (tester) async {
    await tester.runAsync(() async {
      repo.controller.add([row('notes')]);
      repo.details['notes'] = Completer<SkillData>()
        ..complete({'instructions': 'Only use pasted notes'});
      await Future<void>.delayed(Duration.zero);
    });
    await tester.pumpWidget(
      ShadApp(
        theme: ZoraTheme.lightTheme,
        home: SkillsPage(viewModel: vm),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('导入技能'), findsOneWidget);
    expect(find.text('本地智能体技能'), findsOneWidget);
    expect(vm.detail, isNull);
    await tester.tap(find.text('详情'));
    await tester.pumpAndSettle();
    expect(vm.detail?.instructions, 'Only use pasted notes');
    expect(
      find.byWidgetPredicate(
        (w) => w is SelectableText && w.data == 'Only use pasted notes',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('关闭详情'));
    await tester.pumpAndSettle();
    repo.desktop = false;
    await tester.binding.setSurfaceSize(const Size(340, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    repo.controller.add([row('notes')]);
    await tester.pumpAndSettle();
    expect(find.text('导入技能'), findsNothing);
    expect(find.byType(ShadSwitch), findsNothing);
    await tester.tap(find.text('详情'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('请在运行 Agent 的桌面端管理技能。'),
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
      repo.controller.add([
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
      await tester.pumpWidget(
        ShadApp(
          theme: ZoraTheme.lightTheme,
          home: SkillsPage(
            viewModel: vm,
            onUseSkill: (choice) => chosen = choice,
          ),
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
      expect(find.text('内置技能 · 支持自动意图匹配'), findsOneWidget);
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
      expect(vm.inspected, isNull);
      expect(find.byType(Dialog), findsNothing);
    },
  );

  testWidgets(
    'narrow dark detail scrolls to versions and protects disabled skills',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(340, 580));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      repo.controller.add([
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
      await tester.pumpWidget(
        ShadApp(
          theme: ZoraTheme.darkTheme,
          home: SkillsPage(
            viewModel: vm,
            onUseSkill: (_) => fail('Disabled skill selected'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('详情'));
      await tester.pumpAndSettle();
      expect(find.text('仅手动选择'), findsOneWidget);
      final use = find.widgetWithText(FilledButton, '在对话中使用');
      expect(tester.widget<FilledButton>(use).onPressed, isNull);
      final button = tester.getRect(use);
      await tester.tap(find.text('工具与权限'));
      await tester.pumpAndSettle();
      expect(find.textContaining('查看状态'), findsOneWidget);
      await tester.ensureVisible(find.text('最近使用'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('最近使用'));
      await tester.pumpAndSettle();
      expect(find.textContaining('手动 · completed'), findsOneWidget);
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
      expect(vm.detail, isNull);
    },
  );

  testWidgets(
    'Stitch grid, approval labels, filtering, toggle failure and close',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(726, 550));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var closed = false;
      repo.controller.add([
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
      await tester.pumpWidget(
        ShadApp(
          theme: ZoraTheme.lightTheme,
          home: SkillsPage(viewModel: vm, onClose: () => closed = true),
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
      expect(vm.skills.last.enabled, isFalse);
      await tester.tap(find.byTooltip('关闭提示'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('筛选与更多操作'));
      await tester.pumpAndSettle();
      expect(find.text('刷新技能'), findsOneWidget);
      expect(find.text('测试匹配'), findsOneWidget);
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
      repo.controller.add([
        {
          ...row('one'),
          'name': name,
          'description': '历史对话与权限说明' * 18,
          'issue': '缺少工具',
        },
        row('two'),
      ]);
      await tester.pumpWidget(
        ShadApp(
          theme: ZoraTheme.darkTheme,
          home: SkillsPage(viewModel: vm, onClose: () {}),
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
      repo.controller.add([
        row('notes'),
        {...row('other'), 'description': '其他'},
      ]);
      SkillChoice? picked;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  picked = await showDialog<SkillChoice>(
                    context: context,
                    builder: (_) => SkillPicker(vm),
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
