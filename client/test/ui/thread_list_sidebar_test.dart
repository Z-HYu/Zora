import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadApp;
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/features/runs/widgets/thread_action_menu.dart';
import 'package:zora_flutter/features/runs/widgets/thread_list_sidebar.dart';
import 'package:zora_flutter/theme.dart';

import '../support/fake_agent_transport.dart';
import '../support/test_run_actions.dart';

void main() {
  late FakeAgentTransport transport;
  late TestGesture mouse;
  final actions = find.byTooltip('会话操作');
  final first = find.text('Alpha');
  final second = find.text('Beta');

  void sendList() {
    transport.emit(
      ZoraEvent(
        eventId: 'list-${transport.lastThreadsCommandId}',
        type: 'thread.list_response',
        seq: 0,
        createdAt: 1,
        scope: 'local',
        source: 'system',
        payload: {
          'command_id': transport.lastThreadsCommandId,
          'threads': [
            {'id': 'a', 'title': 'Alpha', 'status': 'completed'},
            {
              'id': 'b',
              'title': 'Beta',
              'status': 'completed',
              'latest_run_id': 'last-b',
              'updated_at': DateTime(2020, 12, 17).millisecondsSinceEpoch,
            },
          ],
        },
      ),
    );
  }

  void scenario(String name, WidgetTesterCallback check) {
    testWidgets(name, (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      transport = FakeAgentTransport();
      final runs = TestRunActions(transport: transport)..start();
      mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer();
      try {
        transport.connect();
        sendList();
        await tester.pumpWidget(
          runs.wrap(
            ShadApp(
              theme: ZoraTheme.lightTheme,
              home: Scaffold(
                body: SizedBox(
                  width: 224,
                  child: ThreadListSidebar(
                    isSettingsOpen: false,
                    isSkillsOpen: false,
                    onThreadSelected: runs.selectThread,
                    onThreadDeleted: runs.deleteThread,
                    onThreadRenamed: runs.renameThread,
                    onNewChatTap: () => runs.selectThread(null),
                    onSettingsTap: () {},
                    onSkillsTap: () {},
                    onFormatTimeLabel: runs.formatTimeLabel,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await check(tester);
      } finally {
        await mouse.removePointer();
        await tester.pumpWidget(const SizedBox.shrink());
        runs.dispose();
        transport.dispose();
      }
    });
  }

  Future<void> openMenu(WidgetTester tester) async {
    await mouse.moveTo(tester.getCenter(second));
    await tester.pumpAndSettle();
    await tester.tap(actions);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  scenario('menu aligns with the row and uses desktop type sizes', (
    tester,
  ) async {
    Rect surface(Finder child) => tester.getRect(
      find.ancestor(of: child, matching: find.byType(Material)).first,
    );
    final row = surface(second);
    expect(row.size, const Size(208, 32));
    expect(tester.getSize(find.byType(TextField)), const Size(208, 38));
    expect(tester.widget<Text>(second).style!.fontSize, 11.5);
    await openMenu(tester);
    expect(tester.getSize(actions), const Size.square(20));
    final menu = surface(find.byType(ThreadActionMenu));
    expect(menu.width, 176);
    expect(menu.topRight, row.bottomRight + const Offset(0, 6));
    expect(tester.widget<Text>(find.text('重命名')).style!.fontSize, 12);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(ThreadActionMenu), findsNothing);
  });

  scenario('export reads the targeted chat without opening it', (tester) async {
    await openMenu(tester);
    await tap(tester, '导出 Markdown');
    expect(transport.commands.last, 'messages:b:null');
    transport.emit(
      ZoraEvent(
        eventId: 'empty',
        type: 'thread.messages_response',
        seq: 0,
        createdAt: 1,
        scope: 'local',
        source: 'system',
        payload: {
          'command_id': transport.lastMessagesCommandId,
          'thread_id': 'b',
          'messages': [],
          'has_more': false,
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('会话暂无可导出的文字消息'), findsOneWidget);
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(actions, findsNothing);
  });

  scenario('hover replaces the date and P pins only in this workspace', (
    tester,
  ) async {
    expect(find.text('12月17日'), findsOneWidget);
    expect(actions, findsNothing);
    expect(tester.getTopLeft(first).dy, lessThan(tester.getTopLeft(second).dy));
    await openMenu(tester);
    expect(find.text('12月17日'), findsNothing);
    for (final label in ['置顶对话', '重命名', '导出 Markdown', '归档会话', '删除对话']) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.pumpAndSettle();
    expect(find.text('置顶对话'), findsNothing);
    expect(tester.getTopLeft(second).dy, lessThan(tester.getTopLeft(first).dy));
    expect(transport.messageCommandIds, isEmpty);

    transport.changeRunScope();
    sendList();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(first).dy, lessThan(tester.getTopLeft(second).dy));
  });

  scenario('search finds archived chats and they can be restored', (
    tester,
  ) async {
    await openMenu(tester);
    await tap(tester, '归档会话');
    expect(second, findsNothing);
    expect(find.text('已归档会话'), findsOneWidget);
    final search = find.byType(TextField);
    await tester.enterText(search, 'BET');
    await tester.pumpAndSettle();
    expect(first, findsNothing);
    expect(second, findsOneWidget);
    await tester.enterText(search, '');
    await tester.pumpAndSettle();
    expect(second, findsNothing);
    await tap(tester, '已归档会话');
    await openMenu(tester);
    await tap(tester, '取消归档');
    expect(find.text('已归档会话'), findsNothing);
    expect(second, findsOneWidget);
  });

  scenario('inline rename cancels on Escape and submits to the thread', (
    tester,
  ) async {
    await openMenu(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pumpAndSettle();
    final editor = find.byType(TextFormField);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.enterText(editor, 'Discard');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(editor, findsNothing);
    expect(second, findsOneWidget);
    expect(
      transport.commands.where((s) => s.startsWith('thread.rename:')),
      isEmpty,
    );

    await openMenu(tester);
    await tap(tester, '重命名');
    await tester.enterText(editor, 'Updated');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(editor, findsNothing);
    expect(transport.commands, contains('thread.rename:b:Updated'));
  });

  scenario('delete awaits confirmation and the Runtime response', (
    tester,
  ) async {
    await openMenu(tester);
    await tap(tester, '删除对话');
    expect(find.textContaining('「Beta」'), findsOneWidget);
    await tap(tester, '取消');
    expect(transport.commands, isNot(contains('delete:b')));
    await openMenu(tester);
    await tap(tester, '删除对话');
    await tap(tester, '确认删除');
    expect(transport.commands, contains('delete:b'));
    expect(second, findsOneWidget);
  });
}
