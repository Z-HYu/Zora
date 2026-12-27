import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/agent_client/agent_transport.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/features/devices/widgets/devices_panel.dart';
import 'package:zora_flutter/theme.dart';
import 'package:zora_flutter/ui/components/buttons.dart';

import '../../support/fake_agent_transport.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AgentClient client;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    client = AgentClient();
    addTearDown(client.dispose);
  });

  Future<void> pumpPanel(
    WidgetTester tester, {
    required Size size,
    AgentTransport? transport,
    Widget panel = const DevicesPanel(),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          agentTransportProvider.overrideWithValue(transport ?? client),
          sharedPreferencesProvider.overrideWithValue(
            await SharedPreferences.getInstance(),
          ),
        ],
        child: ShadApp(
          theme: ZoraTheme.lightTheme,
          darkTheme: ZoraTheme.darkTheme,
          home: Scaffold(body: SingleChildScrollView(child: panel)),
        ),
      ),
    );
    await tester.pump();
  }

  ZoraEvent offer({required int expiresAt}) => ZoraEvent(
    eventId: 'offered',
    type: 'device.pairing_started',
    seq: 0,
    createdAt: DateTime.now().millisecondsSinceEpoch,
    source: 'system',
    scope: 'remote',
    payload: {
      'code': '123456',
      'qrPayload': '{"v":1,"code":"123456"}',
      'expiresAt': expiresAt,
    },
  );

  testWidgets('device errors and unnamed clients use localized labels', (
    tester,
  ) async {
    final transport = FakeAgentTransport()..connect();
    addTearDown(transport.dispose);
    await pumpPanel(tester, size: const Size(1280, 800), transport: transport);
    void emit(String type, Map<String, dynamic> payload) {
      transport.emit(
        ZoraEvent(
          eventId: type,
          type: type,
          seq: 0,
          createdAt: 1,
          source: 'system',
          scope: 'local',
          payload: payload,
        ),
      );
    }

    emit('device.error', {'error': 'local_admin_required'});
    emit('device.list_response', {
      'clients': [
        {'clientId': 'new'},
        {'clientId': 'custom', 'name': 'My Controller'},
      ],
    });
    await tester.pump();
    expect(find.text('请在本机桌面端执行此操作。'), findsOneWidget);
    expect(find.text('控制端'), findsOneWidget);
    expect(find.text('My Controller'), findsOneWidget);
    expect(find.text('local_admin_required'), findsNothing);
  });

  testWidgets('reopening devices never reveals the previous pairing offer', (
    tester,
  ) async {
    final transport = FakeAgentTransport()..connect();
    addTearDown(transport.dispose);
    final open = ValueNotifier(true);
    addTearDown(open.dispose);
    await pumpPanel(
      tester,
      size: const Size(1280, 800),
      transport: transport,
      panel: ValueListenableBuilder(
        valueListenable: open,
        builder: (_, visible, _) =>
            visible ? const DevicesPanel() : const SizedBox.shrink(),
      ),
    );
    await tester.tap(find.text('生成配对码'));
    final response = offer(
      expiresAt: DateTime.now()
          .add(const Duration(minutes: 5))
          .millisecondsSinceEpoch,
    );
    transport.emit(response);
    await tester.pump();
    expect(find.text('123456'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    open.value = false;
    await tester.pumpAndSettle();
    open.value = true;
    await tester.pumpAndSettle();
    expect(find.text('123456'), findsNothing);
    expect(find.byType(QrImageView), findsNothing);
    transport.emit(response);
    await tester.pump();
    expect(find.text('生成配对码'), findsOneWidget);
    expect(
      transport.commands.where((type) => type == 'pairing.start'),
      hasLength(1),
    );
  });

  testWidgets('the server expiry removes the code and QR on an open panel', (
    tester,
  ) async {
    final transport = FakeAgentTransport()..connect();
    addTearDown(transport.dispose);
    await pumpPanel(tester, size: const Size(1280, 800), transport: transport);
    await tester.tap(find.text('生成配对码'));
    final now = DateTime.now();
    transport.emit(
      offer(
        expiresAt: now.add(const Duration(seconds: 15)).millisecondsSinceEpoch,
      ),
    );
    await tester.pump();
    expect(find.text('123456'), findsOneWidget);
    await tester.pump(const Duration(seconds: 16));
    expect(find.text('123456'), findsNothing);
    expect(find.byType(QrImageView), findsNothing);
    expect(find.text('生成配对码'), findsOneWidget);
  });

  testWidgets('compact layout shows pairing code field', (tester) async {
    await pumpPanel(tester, size: const Size(390, 844));
    expect(find.textContaining('输入桌面显示的 6 位配对码'), findsOneWidget);
    expect(find.text('配对'), findsOneWidget);
    expect(find.text('生成配对码'), findsNothing);
  });

  testWidgets('forgetting exposes an explicit reconnect before pairing again', (
    tester,
  ) async {
    client.setPairing(clientId: 'phone', token: 'old', deviceId: 'node');
    await pumpPanel(tester, size: const Size(390, 844));
    expect(find.text('已与桌面端配对'), findsOneWidget);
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
