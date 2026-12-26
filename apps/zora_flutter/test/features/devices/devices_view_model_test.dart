import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/devices/devices_repository.dart';
import 'package:zora_flutter/features/devices/devices_view_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DevicesViewModel vm;
  const channel = MethodChannel('plugins.flutter.io/shared_preferences');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  Future<void> Function()? onTokenWrite;

  setUp(() {
    SharedPreferences.resetStatic();
    onTokenWrite = null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getAll') {
        return {'flutter.${DevicesRepository.clientIdKey}': 'phone'};
      }
      if (call.method == 'setString' &&
          call.arguments['key'] == 'flutter.${DevicesRepository.tokenKey}') {
        await onTokenWrite?.call();
      }
      return true;
    });
    AgentClient().debugReset();
    vm = DevicesViewModel();
  });

  tearDown(() {
    vm.dispose();
    AgentClient().debugReset();
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('pairing stays visible if the socket closes while saving', () async {
    final client = AgentClient();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final url = 'ws://127.0.0.1:${server.port}';
    final commands = <String>[];
    final hello = Completer<String>();
    final persisted = Completer<void>();
    final seen = <bool>[];
    vm.addListener(() => seen.add(vm.isPaired));
    server.listen((request) async {
      final peer = await WebSocketTransformer.upgrade(request);
      peer.listen((frame) {
        final command = jsonDecode(frame as String);
        final type = command['type'] as String;
        commands.add(type);
        if (type == 'device.hello') {
          hello.complete(command['payload']['token'] as String);
        } else if (type == 'device.pair') {
          onTokenWrite = () async {
            final disconnected = client.connectionStatus.firstWhere(
              (up) => !up,
            );
            await peer.close();
            await disconnected;
            persisted.complete();
          };
          peer.add(
            jsonEncode({
              'type': 'CUSTOM',
              'name': 'device.paired',
              'timestamp': 1,
              'metadata': {
                'eventId': 'pair',
                'seq': 0,
                'source': 'system',
                'scope': 'remote',
              },
              'value': {
                'ok': true,
                'client_id': command['payload']['client_id'],
                'device_id': 'node',
                'token': 'new-token',
                'url': url,
              },
            }),
          );
        }
      });
    });
    final connected = client.connectionStatus.firstWhere((up) => up);
    client.connect(url: url);
    await connected;
    await vm.submitCode('123456');
    await persisted.future.timeout(const Duration(seconds: 5));
    await pumpEventQueue();
    expect(client.isConnected, isFalse);
    expect(client.isPaired, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(DevicesRepository.tokenKey), 'new-token');
    expect(vm.isPaired, isTrue);
    expect(seen.last, isTrue);
    expect(commands, isNot(contains('device.hello')));
    client.connect();
    expect(await hello.future.timeout(const Duration(seconds: 5)), 'new-token');
    expect(commands.where((type) => type == 'device.pair'), hasLength(1));
    expect(vm.isPaired, isTrue);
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
            {'clientId': 'phone_1', 'name': 'iPhone', 'online': true},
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
