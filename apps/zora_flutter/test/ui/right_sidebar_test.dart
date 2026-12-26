import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zora_flutter/app/app_bootstrap.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/features/runs/run_providers.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/ui/app_shell.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/runs/widgets/run_trace_inspector.dart';
import 'package:zora_flutter/theme.dart';
import 'package:zora_flutter/ui/widgets/right_sidebar.dart';

import '../support/fake_agent_transport.dart';

const _owner = 'test-sidebar';

Widget shell(
  ProviderContainer container, {
  Map<SidebarPanel, WidgetBuilder> extensions = const {},
  RunTimelineState? timeline,
  String id = 'r',
  ValueChanged<List<PlatformFile>>? onAttach,
  bool dark = false,
}) => UncontrolledProviderScope(
  container: container,
  child: ShadApp(
    theme: ZoraTheme.lightTheme,
    darkTheme: ZoraTheme.darkTheme,
    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
    home: Scaffold(
      body: RightSidebar(
        owner: _owner,
        extensions: extensions,
        child: SizedBox(
          width: 280,
          child: RightSidebarHost(
            selectedThreadId: id,
            timelineState: timeline,
            onAttach: onAttach,
          ),
        ),
      ),
    ),
  ),
);

ZoraEvent event(
  int n,
  String type,
  Map<String, dynamic> payload, {
  bool replay = false,
}) => ZoraEvent(
  eventId: 'e$n',
  type: type,
  runId: 'r',
  runSeq: 1,
  threadId: 't',
  createdAt: n,
  seq: n,
  source: 'agent',
  scope: 'local',
  traceId: 'long_trace_id_for_layout',
  payload: payload,
  isReplay: replay,
);

void main() {
  late RightSidebarController controller;
  late ProviderContainer container;
  SidebarState sidebar() =>
      container.read(rightSidebarControllerProvider(_owner));
  setUp(() {
    container = ProviderContainer.test();
    final provider = rightSidebarControllerProvider(_owner);
    container.listen(provider, (_, _) {});
    controller = container.read(provider.notifier);
  });

  test('only a new live generation request switches an open trace once', () {
    ZoraEvent request(int n, {bool replay = false}) => event(
      n,
      'tool.requested',
      {'tool_name': 'image.generate', 'tool_call_id': 't$n'},
      replay: replay,
    );
    controller.observeThread('t', request(1));
    controller.observeThread('t', request(2, replay: true));
    expect(sidebar().panel, SidebarPanel.trace);
    controller.observeThread('t', request(3));
    expect(sidebar().panel, SidebarPanel.media);
    expect(sidebar().isPinned, isFalse);
    controller.show(SidebarPanel.trace);
    controller.observeThread('t', null);
    controller.observeThread('t', request(3));
    expect(sidebar().panel, SidebarPanel.trace);
    controller.close();
    controller.observeThread('t', request(6));
    expect(sidebar().isOpen, isFalse);
    controller.show(sidebar().panel);
    controller.observeThread('t', request(6));
    expect(sidebar().panel, SidebarPanel.trace);
    expect(sidebar().isPinned, isTrue);
    controller.observeThread('other', null);
    controller.observeThread('t', request(7));
    expect(sidebar().panel, SidebarPanel.trace);
  });

  testWidgets('switches from the real trace, returns via the menu and closes', (
    tester,
  ) async {
    final state = RunTimelineState(
      displayRunId: 'r',
      events: [event(1, 'run.started', {}), event(2, 'run.completed', {})],
      runStatus: 'completed',
    );
    await tester.pumpWidget(shell(container, timeline: state));
    expect(find.byType(RunTraceInspector), findsOneWidget);
    expect(find.byTooltip('复制完整 Trace JSON'), findsOneWidget);
    await tester.tap(find.text('Run Turn'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('复制节点详情'), findsOneWidget);
    await tester.tap(find.text('链路追踪'));
    await tester.pumpAndSettle();
    expect(find.text('插件面板'), findsNothing);
    await tester.tap(find.text('媒体与附件面板'));
    await tester.pumpAndSettle();
    expect(find.text('本会话媒体 (0)'), findsOneWidget);
    expect(find.byType(RunTraceInspector), findsNothing);
    await tester.tap(find.text('媒体与附件面板'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('链路追踪'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('复制完整 Trace JSON'), findsOneWidget);
    expect(find.byTooltip('复制节点详情'), findsOneWidget);
    await tester.tap(find.byTooltip('收起侧栏'));
    await tester.pumpAndSettle();
    expect(sidebar().isOpen, isFalse);
    expect(find.byType(RunTraceInspector), findsNothing);
    controller.show(SidebarPanel.media);
    await tester.pumpAndSettle();
    expect(find.text('媒体与附件面板'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'registered extensions can switch the host and no hidden panel stays active',
    (tester) async {
      final extensions = <SidebarPanel, WidgetBuilder>{
        SidebarPanel.plugin: (context) => TextButton(
          onPressed: () => RightSidebar.of(context).show(SidebarPanel.media),
          child: const Text('插件入口'),
        ),
      };
      controller.show(SidebarPanel.plugin);
      await tester.pumpWidget(
        shell(container, dark: true, extensions: extensions),
      );
      await tester.tap(find.text('插件入口'));
      await tester.pumpAndSettle();
      expect(find.text('插件入口'), findsNothing);
      expect(find.text('媒体与附件面板'), findsOneWidget);
      expect(
        tester.widget<DropTarget>(find.byType(DropTarget)).enable,
        isFalse,
      );
      controller.show(SidebarPanel.plugin);
      await tester.pump();
      await tester.pumpWidget(shell(container, dark: true));
      await tester.pump();
      expect(find.byType(RunTraceInspector), findsOneWidget);
    },
  );

  testWidgets('a session change cancels in-flight paste and clears old media', (
    tester,
  ) async {
    controller.show(SidebarPanel.media);
    final files = <PlatformFile>[];
    const channel = MethodChannel('pasteboard');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final pending = Completer<List<String>>();
    messenger.setMockMethodCallHandler(channel, (call) => pending.future);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final state = RunTimelineState(
      events: [
        event(1, 'message.started', {
          'role': 'user',
          'message_id': 'm',
          'attachments': [
            {
              'path': '/not-found/images/a.png',
              'name': 'a.png',
              'kind': 'image',
            },
            {'path': '/not-found/p.csv', 'name': 'p.csv', 'kind': 'file'},
          ],
        }),
      ],
    );
    await tester.pumpWidget(
      shell(container, timeline: state, onAttach: files.addAll),
    );
    expect(find.text('本会话媒体 (1)'), findsOneWidget);
    expect(find.text('p.csv'), findsOneWidget);
    await tester.tap(find.byTooltip('粘贴图片或文件'));
    await tester.pumpWidget(
      shell(container, id: 'new', onAttach: files.addAll),
    );
    pending.complete([File('pubspec.yaml').absolute.path]);
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pumpAndSettle();
    expect(find.text('本会话媒体 (0)'), findsOneWidget);
    expect(find.text('p.csv'), findsNothing);
    expect(files, isEmpty);
  });
  testWidgets(
    'the desktop shell follows generation and reopens the same panel',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final client = AgentClient();
      addTearDown(() {
        client.dispose();
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1310, 800);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            agentTransportProvider.overrideWithValue(client),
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
      await tester.pump();
      expect(find.byType(RunTraceInspector), findsOneWidget);
      client.eventController.add(event(1, 'run.started', {}));
      await tester.pump();
      client.eventController.add(
        event(2, 'tool.requested', {
          'tool_name': 'image.generate',
          'tool_call_id': 't',
        }),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('媒体与附件面板'), findsOneWidget);
      expect(
        tester.getSize(find.byType(RightSidebarHost)).width,
        254, // Shared 256 px panel minus the two 1 px borders.
      );
      await tester.tap(
        find.descendant(
          of: find.byType(RightSidebarHost),
          matching: find.byTooltip('收起侧栏'),
        ),
      );
      await tester.pump();
      expect(find.byType(RightSidebarHost), findsNothing);
      await tester.tap(find.text('MEDIA'));
      await tester.pump();
      expect(find.text('媒体与附件面板'), findsOneWidget);
      const picker = MethodChannel('miguelruivo.flutter.plugins.filepicker');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final file = File('pubspec.yaml').absolute;
      messenger.setMockMethodCallHandler(
        picker,
        (call) async => [
          {
            'path': file.path,
            'name': 'pubspec.yaml',
            'size': file.lengthSync(),
          },
        ],
      );
      addTearDown(() => messenger.setMockMethodCallHandler(picker, null));
      await tester.tap(find.text('点击或拖拽文件到此上传'));
      await tester.pump();
      expect(find.text('pubspec.yaml'), findsOneWidget);
      expect(find.byTooltip('移除附件'), findsOneWidget);
      expect(find.text('本会话媒体 (0)'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'seeds the sidebar baseline for a run started before the shell mounts',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final fake = FakeAgentTransport();
      final boot = AppBootstrap.initialize(
        prefs: prefs,
        transport: fake,
        agentUrl: 'ws://fake',
      );
      addTearDown(boot.dispose);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      fake.emit(event(1, 'run.started', {}));
      await tester.pump();
      expect(boot.container.read(runActionsProvider).selectedThreadId, 't');

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1310, 800);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: boot.container,
          child: ShadApp(
            theme: ZoraTheme.lightTheme,
            home: const ZoraAppShell(),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(RunTraceInspector), findsOneWidget);

      fake.emit(
        event(2, 'tool.requested', {
          'tool_name': 'image.generate',
          'tool_call_id': 't',
        }),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('媒体与附件面板'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'previews and inserts real media, drops and pastes into the composer callback',
    (tester) async {
      controller.show(SidebarPanel.media);
      final dir = Directory.systemTemp.createTempSync('media_panel_test_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final image = File('${dir.path}/user.png')
        ..writeAsBytesSync(
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
          ),
        );
      final file = File('${dir.path}/data.csv')..writeAsStringSync('one,two');
      final timeline = RunTimelineState(
        events: [
          event(1, 'message.started', {
            'message_id': 'm',
            'role': 'user',
            'attachments': [
              {'kind': 'file', 'path': file.path},
              {'kind': 'image', 'path': image.path},
            ],
          }),
        ],
      );
      late Completer<List<PlatformFile>> received;
      await tester.pumpWidget(
        shell(
          container,
          timeline: timeline,
          onAttach: (files) => received.complete(files),
        ),
      );
      await tester.pumpAndSettle();
      final target = find.byType(DropTarget);
      final thumbnail = find.descendant(
        of: find.byType(RightSidebarHost),
        matching: find.byType(Image),
      );
      await tester.tap(thumbnail);
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(tester.widget<DropTarget>(target).enable, isFalse);
      await tester.tap(find.byTooltip('关闭预览'));
      await tester.pumpAndSettle();
      expect(tester.widget<DropTarget>(target).enable, isTrue);
      Future<void> check(
        Future<void> Function() action,
        String expected,
      ) async {
        await tester.runAsync(() async {
          received = Completer<List<PlatformFile>>();
          await action();
          final files = await received.future.timeout(
            const Duration(seconds: 2),
          );
          expect(files.single.path, expected);
        });
        await tester.pump();
      }

      await check(() => tester.tap(find.byTooltip('插入 user.png')), image.path);
      await check(() => tester.tap(find.text('data.csv')), file.path);
      await check(() async {
        tester.widget<DropTarget>(target).onDragDone!(
          DropDoneDetails(
            files: [DropItemFile(file.path)],
            localPosition: Offset.zero,
            globalPosition: Offset.zero,
          ),
        );
      }, file.path);

      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const clipboard = MethodChannel('pasteboard');
      messenger.setMockMethodCallHandler(
        clipboard,
        (call) async => [file.path],
      );
      addTearDown(() => messenger.setMockMethodCallHandler(clipboard, null));
      await check(() => tester.tap(find.byTooltip('粘贴图片或文件')), file.path);
      await check(() async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      }, file.path);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
