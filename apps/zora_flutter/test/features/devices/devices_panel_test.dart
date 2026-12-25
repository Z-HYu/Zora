import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/features/devices/devices_view_model.dart';
import 'package:zora_flutter/features/devices/widgets/devices_panel.dart';
import 'package:zora_flutter/theme.dart';
import 'package:zora_flutter/ui/components/buttons.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AgentClient().debugReset();
  });

  tearDown(() {
    AgentClient().debugReset();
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
      ProviderScope(
        overrides: [agentTransportProvider.overrideWithValue(AgentClient())],
        child: ShadApp(
          theme: ZoraTheme.lightTheme,
          darkTheme: ZoraTheme.darkTheme,
          home: Scaffold(
            body: SingleChildScrollView(child: DevicesPanel(viewModel: vm)),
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

  testWidgets('forgetting exposes an explicit reconnect before pairing again', (
    tester,
  ) async {
    final client = AgentClient()
      ..setPairing(clientId: 'phone', token: 'old', deviceId: 'node');
    await pumpPanel(tester, size: const Size(390, 844));
    expect(find.text('已配对到桌面 Node'), findsOneWidget);
    await tester.tap(find.text('解除配对'));
    await tester.pumpAndSettle();
    expect(client.isPaired, isFalse);
    expect(find.text('解除配对'), findsNothing);
    expect(find.byTooltip('重新连接'), findsOneWidget);
    final pair = tester.widget<ZoraButton>(
      find.widgetWithText(ZoraButton, '配对'),
    );
    expect(pair.onPressed, isNull);
    expect(client.isConnected, isFalse);
  });

  testWidgets('desktop layout shows generate-code action', (tester) async {
    await pumpPanel(tester, size: const Size(1280, 800));
    final start = tester.widget<ZoraButton>(
      find.widgetWithText(ZoraButton, '生成配对码'),
    );
    expect(start.onPressed, isNull);
    expect(find.byTooltip('重新连接'), findsOneWidget);
    expect(find.textContaining('输入桌面显示的 6 位配对码'), findsNothing);
  });
}
