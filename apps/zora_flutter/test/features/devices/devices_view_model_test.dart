import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/devices/devices_repository.dart';
import 'package:zora_flutter/features/devices/devices_view_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DevicesViewModel vm;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AgentClient.autoReconnect = false;
    AgentClient().debugReset();
    vm = DevicesViewModel();
  });

  tearDown(() {
    vm.dispose();
    AgentClient().debugReset();
    AgentClient.autoReconnect = true;
  });

  test('device.list_response fills node and clients', () async {
    AgentClient().eventController.add(
      ZoraEvent(
        eventId: 'e1',
        type: 'device.list_response',
        seq: 0,
        createdAt: 1,
        source: 'system',
        scope: 'remote',
        payload: {
          'node': {
            'deviceId': 'node_abc',
            'name': 'Mac',
            'url': 'ws://127.0.0.1:8080',
          },
          'clients': [
            {
              'clientId': 'phone_1',
              'name': 'iPhone',
              'online': true,
            },
          ],
        },
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(vm.node?['deviceId'], 'node_abc');
    expect(vm.clients, hasLength(1));
    expect(vm.clients.first['name'], 'iPhone');
    expect(vm.isLoading, isFalse);
  });

  test('device.pairing_started exposes code and qr payload', () async {
    AgentClient().eventController.add(
      ZoraEvent(
        eventId: 'e2',
        type: 'device.pairing_started',
        seq: 0,
        createdAt: 1,
        source: 'system',
        scope: 'remote',
        payload: {
          'code': '123456',
          'qrPayload': '{"v":1,"code":"123456"}',
          'url': 'ws://127.0.0.1:8080',
        },
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(vm.pairingCode, '123456');
    expect(vm.qrPayload, contains('123456'));
  });

  test('device.paired persists token onto AgentClient', () async {
    AgentClient().eventController.add(
      ZoraEvent(
        eventId: 'e3',
        type: 'device.paired',
        seq: 0,
        createdAt: 1,
        source: 'system',
        scope: 'remote',
        payload: {
          'ok': true,
          'token': 'tok_abc',
          'device_id': 'node_abc',
          'client_id': 'phone_1',
          'url': 'ws://127.0.0.1:8080',
        },
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(vm.isPaired, isTrue);
    expect(AgentClient().isPaired, isTrue);
    expect(AgentClient().targetDeviceId, 'node_abc');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(DevicesRepository.tokenKey), 'tok_abc');
  });
}
