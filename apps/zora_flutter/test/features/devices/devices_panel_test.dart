import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/devices/devices_view_model.dart';
import 'package:zora_flutter/features/devices/widgets/devices_panel.dart';
import 'package:zora_flutter/theme.dart';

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

  Future<DevicesViewModel> pumpPanel(
    WidgetTester tester, {
    required Size size,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final vm = DevicesViewModel();
    addTearDown(vm.dispose);

    await tester.pumpWidget(
      ShadApp(
        theme: ZoraTheme.lightTheme,
        darkTheme: ZoraTheme.darkTheme,
        home: Scaffold(
          body: SingleChildScrollView(
            child: DevicesPanel(viewModel: vm),
          ),
        ),
      ),
    );
    await tester.pump();
    return vm;
  }

  testWidgets('compact layout shows pairing code field', (tester) async {
    await pumpPanel(tester, size: const Size(390, 844));
    expect(find.textContaining('输入桌面显示的 6 位配对码'), findsOneWidget);
    expect(find.text('配对'), findsOneWidget);
    expect(find.text('生成配对码'), findsNothing);
  });

  testWidgets('desktop layout shows generate-code action', (tester) async {
    await pumpPanel(tester, size: const Size(1280, 800));
    expect(find.text('生成配对码'), findsOneWidget);
    expect(find.textContaining('输入桌面显示的 6 位配对码'), findsNothing);
  });
}
