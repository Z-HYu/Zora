import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/features/runs/widgets/run_media_panel.dart';
import 'package:zora_flutter/features/runs/widgets/run_trace_inspector.dart';
import 'package:zora_flutter/features/runs/widgets/thread_list_sidebar.dart';
import 'package:zora_flutter/theme.dart';
import 'package:zora_flutter/ui/app_shell.dart';
import 'package:zora_flutter/ui/shell_layout.dart';
import 'package:zora_flutter/ui/sidebar_width_controller.dart';
import 'package:zora_flutter/ui/widgets/right_sidebar.dart';
import 'package:zora_flutter/ui/widgets/sidebar_resize_handle.dart';

import '../support/fake_agent_transport.dart';

const _leftHandleKey = ValueKey('left-sidebar-resize-handle');
const _rightHandleKey = ValueKey('right-sidebar-resize-handle');

Future<({SharedPreferences prefs, FakeAgentTransport fake})> _pumpDesktopShell(
  WidgetTester tester, {
  Size size = const Size(1280, 800),
  Map<String, Object> initialPrefs = const {},
  ThemeMode themeMode = ThemeMode.light,
}) async {
  SharedPreferences.setMockInitialValues(initialPrefs);
  final prefs = await SharedPreferences.getInstance();
  final fake = FakeAgentTransport()..connect();
  addTearDown(fake.dispose);
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        agentTransportProvider.overrideWithValue(fake),
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: ShadApp(
        theme: ZoraTheme.lightTheme,
        darkTheme: ZoraTheme.darkTheme,
        themeMode: themeMode,
        home: const ZoraAppShell(),
      ),
    ),
  );
  await tester.pump();
  return (prefs: prefs, fake: fake);
}

Future<void> _disposeShell(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _doubleTap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.tap(finder);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SidebarWidthController', () {
    test(
      'loads defaults, restores valid values, and clamps invalid values',
      () async {
        SharedPreferences.setMockInitialValues({});
        var prefs = await SharedPreferences.getInstance();
        final defaults = ProviderContainer.test(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        );
        expect(defaults.read(sidebarWidthControllerProvider), (
          left: ShellLayout.leftSidebarDefaultWidth,
          right: ShellLayout.rightSidebarDefaultWidth,
        ));

        SharedPreferences.setMockInitialValues({
          SidebarWidthController.leftWidthKey: 280.4,
          SidebarWidthController.rightWidthKey: 330.6,
        });
        prefs = await SharedPreferences.getInstance();
        final restored = ProviderContainer.test(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        );
        expect(restored.read(sidebarWidthControllerProvider), (
          left: 280.0,
          right: 331.0,
        ));

        SharedPreferences.setMockInitialValues({
          SidebarWidthController.leftWidthKey: 50.0,
          SidebarWidthController.rightWidthKey: 999.0,
        });
        prefs = await SharedPreferences.getInstance();
        final clamped = ProviderContainer.test(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        );
        expect(clamped.read(sidebarWidthControllerProvider), (
          left: ShellLayout.leftSidebarMinWidth,
          right: ShellLayout.rightSidebarMaxWidth,
        ));
      },
    );

    test(
      'supports preview updates, persistence on commit, and reset key removal',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final container = ProviderContainer.test(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        );
        final notifier = container.read(
          sidebarWidthControllerProvider.notifier,
        );

        notifier.setLeftWidth(270, persist: false);
        notifier.setRightWidth(310, persist: false);
        expect(container.read(sidebarWidthControllerProvider), (
          left: 270.0,
          right: 310.0,
        ));
        expect(prefs.getDouble(SidebarWidthController.leftWidthKey), isNull);
        expect(prefs.getDouble(SidebarWidthController.rightWidthKey), isNull);

        // 即使内存值与上一次预览帧相同，显式 commit 仍应写入磁盘。
        notifier.setLeftWidth(270, persist: true);
        notifier.setRightWidth(310, persist: true);
        expect(prefs.getDouble(SidebarWidthController.leftWidthKey), 270.0);
        expect(prefs.getDouble(SidebarWidthController.rightWidthKey), 310.0);

        notifier.resetLeftWidth();
        notifier.resetRightWidth();
        expect(container.read(sidebarWidthControllerProvider), (
          left: ShellLayout.leftSidebarDefaultWidth,
          right: ShellLayout.rightSidebarDefaultWidth,
        ));
        expect(prefs.containsKey(SidebarWidthController.leftWidthKey), isFalse);
        expect(
          prefs.containsKey(SidebarWidthController.rightWidthKey),
          isFalse,
        );
      },
    );
  });

  group('ZoraAppShell sidebar resize', () {
    testWidgets('keeps default widths pixel-identical', (tester) async {
      await _pumpDesktopShell(tester);
      expect(tester.getSize(find.byType(ThreadListSidebar)).width, 224);
      // 256px 外框宽度减去左右各 1px 边框。
      expect(tester.getSize(find.byType(RightSidebarHost)).width, 254);
      expect(find.byKey(_leftHandleKey), findsOneWidget);
      expect(find.byKey(_rightHandleKey), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _disposeShell(tester);
    });

    testWidgets(
      'drags left handle, shows floating pill, clamps, persists, and resets',
      (tester) async {
        final (:prefs, fake: _) = await _pumpDesktopShell(tester);
        final leftHandle = find.byKey(_leftHandleKey);

        final widen = await tester.startGesture(tester.getCenter(leftHandle));
        await widen.moveBy(const Offset(40, 0));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));

        expect(tester.getSize(find.byType(ThreadListSidebar)).width, 264);
        expect(find.text('264px'), findsOneWidget);
        expect(prefs.getDouble(SidebarWidthController.leftWidthKey), isNull);

        await widen.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));

        expect(find.text('264px'), findsNothing);
        expect(prefs.getDouble(SidebarWidthController.leftWidthKey), 264.0);

        final toMax = await tester.startGesture(tester.getCenter(leftHandle));
        await toMax.moveBy(const Offset(300, 0));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(tester.getSize(find.byType(ThreadListSidebar)).width, 360);
        expect(find.text('360px'), findsOneWidget);
        await toMax.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(prefs.getDouble(SidebarWidthController.leftWidthKey), 360.0);

        final toMin = await tester.startGesture(tester.getCenter(leftHandle));
        await toMin.moveBy(const Offset(-300, 0));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(tester.getSize(find.byType(ThreadListSidebar)).width, 168);
        expect(find.text('168px'), findsOneWidget);
        await toMin.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(prefs.getDouble(SidebarWidthController.leftWidthKey), 168.0);
        expect(tester.takeException(), isNull);

        await _doubleTap(tester, leftHandle);
        expect(tester.getSize(find.byType(ThreadListSidebar)).width, 224);
        expect(prefs.containsKey(SidebarWidthController.leftWidthKey), isFalse);
        expect(tester.takeException(), isNull);
        await _disposeShell(tester);
      },
    );

    testWidgets(
      'drags right handle across trace and media panels, clamps, persists, and resets',
      (tester) async {
        final (:prefs, :fake) = await _pumpDesktopShell(tester);
        final rightHandle = find.byKey(_rightHandleKey);
        expect(find.byType(RunTraceInspector), findsOneWidget);

        final widen = await tester.startGesture(tester.getCenter(rightHandle));
        await widen.moveBy(const Offset(-60, 0));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));

        expect(tester.getSize(find.byType(RightSidebarHost)).width, 314);
        expect(find.text('316px'), findsOneWidget);
        expect(prefs.getDouble(SidebarWidthController.rightWidthKey), isNull);

        await widen.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));

        expect(find.text('316px'), findsNothing);
        expect(prefs.getDouble(SidebarWidthController.rightWidthKey), 316.0);

        final toMax = await tester.startGesture(tester.getCenter(rightHandle));
        await toMax.moveBy(const Offset(-300, 0));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(tester.getSize(find.byType(RightSidebarHost)).width, 438);
        expect(find.text('440px'), findsOneWidget);
        await toMax.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(prefs.getDouble(SidebarWidthController.rightWidthKey), 440.0);

        final toMin = await tester.startGesture(tester.getCenter(rightHandle));
        await toMin.moveBy(const Offset(300, 0));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(tester.getSize(find.byType(RightSidebarHost)).width, 218);
        expect(find.text('220px'), findsOneWidget);
        await toMin.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(prefs.getDouble(SidebarWidthController.rightWidthKey), 220.0);
        expect(tester.takeException(), isNull);

        // 切换到媒体面板验证 220px 最小宽度下无溢出。
        fake.emit(
          ZoraEvent(
            eventId: 'e1',
            type: 'run.started',
            runId: 'r',
            runSeq: 1,
            threadId: 't',
            createdAt: 1,
            seq: 1,
            source: 'agent',
            scope: 'local',
            payload: const {},
          ),
        );
        await tester.pump();
        fake.emit(
          ZoraEvent(
            eventId: 'e2',
            type: 'tool.requested',
            runId: 'r',
            runSeq: 1,
            threadId: 't',
            createdAt: 2,
            seq: 2,
            source: 'agent',
            scope: 'local',
            payload: const {'tool_name': 'image.generate', 'tool_call_id': 'c'},
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(RunMediaPanel), findsOneWidget);
        expect(tester.getSize(find.byType(RightSidebarHost)).width, 218);
        expect(tester.takeException(), isNull);

        await _doubleTap(tester, rightHandle);
        expect(tester.getSize(find.byType(RightSidebarHost)).width, 254);
        expect(
          prefs.containsKey(SidebarWidthController.rightWidthKey),
          isFalse,
        );
        expect(tester.takeException(), isNull);
        await _disposeShell(tester);
      },
    );

    testWidgets(
      'compresses extreme persisted widths on narrow desktop and restores on widen',
      (tester) async {
        await _pumpDesktopShell(
          tester,
          initialPrefs: {
            SidebarWidthController.leftWidthKey: 360.0,
            SidebarWidthController.rightWidthKey: 440.0,
          },
        );
        expect(tester.getSize(find.byType(ThreadListSidebar)).width, 360);
        expect(tester.getSize(find.byType(RightSidebarHost)).width, 438);

        // 收起再展开以固定右侧栏，使其在 840px 窄桌面下仍保持可见。
        await tester.tap(
          find.descendant(
            of: find.byType(RightSidebarHost),
            matching: find.byTooltip('收起侧栏'),
          ),
        );
        await tester.pump();
        await tester.tap(find.text('TRACE'));
        await tester.pump();
        expect(find.byType(RightSidebarHost), findsOneWidget);

        tester.view.physicalSize = const Size(840, 800);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        final narrowLeft = tester.getSize(find.byType(ThreadListSidebar)).width;
        final narrowRight =
            tester.getSize(find.byType(RightSidebarHost)).width + 2;
        expect(narrowLeft + narrowRight, lessThanOrEqualTo(432));
        expect(tester.takeException(), isNull);

        tester.view.physicalSize = const Size(1280, 800);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(tester.getSize(find.byType(ThreadListSidebar)).width, 360);
        expect(tester.getSize(find.byType(RightSidebarHost)).width, 438);
        expect(tester.takeException(), isNull);
        await _disposeShell(tester);
      },
    );

    testWidgets('renders resize handles and pill cleanly in dark theme', (
      tester,
    ) async {
      await _pumpDesktopShell(tester, themeMode: ThemeMode.dark);
      final leftHandle = find.byKey(_leftHandleKey);
      final gesture = await tester.startGesture(tester.getCenter(leftHandle));
      await gesture.moveBy(const Offset(24, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      expect(find.text('248px'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('248px'), findsNothing);
      await _disposeShell(tester);
    });

    testWidgets('does not mount resize handles in compact layout', (
      tester,
    ) async {
      await _pumpDesktopShell(tester, size: const Size(390, 844));
      expect(find.byType(SidebarResizeHandle), findsNothing);
      expect(tester.takeException(), isNull);
      await _disposeShell(tester);
    });
  });
}
