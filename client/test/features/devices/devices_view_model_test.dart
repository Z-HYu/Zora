import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/devices/devices_repository.dart';
import 'package:zora_flutter/features/devices/devices_providers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;
  late AgentClient client;
  DeviceState read() => container.read(deviceSessionProvider);
  const channel = MethodChannel('plugins.flutter.io/shared_preferences');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  Future<void> Function()? onTokenWrite;

  setUp(() async {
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
    client = AgentClient();
    container = ProviderContainer(
      overrides: [
        agentTransportProvider.overrideWithValue(client),
        sharedPreferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
      ],
    );
    container.read(deviceSessionProvider);
  });

  tearDown(() {
    container.dispose();
    client.dispose();
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('pairing stays visible if the socket closes while saving', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final url = 'ws://127.0.0.1:${server.port}';
    final commands = <String>[];
    final hello = Completer<String>();
    final persisted = Completer<void>();
    final seen = <bool>[];
    container.listen(
      deviceSessionProvider,
      (_, next) => seen.add(next.isPaired),
    );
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
    await container.read(deviceSessionProvider.notifier).submitCode('123456');
    await persisted.future.timeout(const Duration(seconds: 5));
    await pumpEventQueue();
    expect(client.isConnected, isFalse);
    expect(client.isPaired, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(DevicesRepository.tokenKey), 'new-token');
    expect(read().isPaired, isTrue);
    expect(seen.last, isTrue);
    expect(commands, isNot(contains('device.hello')));
    client.connect();
    expect(await hello.future.timeout(const Duration(seconds: 5)), 'new-token');
    expect(commands.where((type) => type == 'device.pair'), hasLength(1));
    expect(read().isPaired, isTrue);
  });

  test('device.list_response fills node and clients', () async {
    client.eventController.add(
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
              'token': 'private',
            },
          ],
        },
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(read().node?['deviceId'], 'node_abc');
    expect(read().clients, hasLength(1));
    expect(read().clients.first['name'], 'iPhone');
    expect(read().clients.first, isNot(contains('token')));
  });

  test('a new pairing consumes the code, an older presence does not', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final issued = DateTime.now().millisecondsSinceEpoch;
    server.listen((request) async {
      final peer = await WebSocketTransformer.upgrade(request);
      peer.listen((frame) {
        final command = jsonDecode(frame as String);
        expect(command['type'], 'device.pairing.start');
        peer.add(
          jsonEncode({
            'type': 'CUSTOM',
            'name': 'device.pairing_started',
            'timestamp': issued,
            'metadata': {
              'eventId': 'offer',
              'seq': 0,
              'source': 'system',
              'scope': 'remote',
            },
            'value': {
              'code': '123456',
              'qrPayload': '{"v":1,"code":"123456"}',
              'expiresAt': issued + const Duration(minutes: 5).inMilliseconds,
            },
          }),
        );
      });
    });
    final up = client.connectionStatus.firstWhere((up) => up);
    client.connect(url: 'ws://127.0.0.1:${server.port}');
    await up.timeout(const Duration(seconds: 5));
    final offered = Completer<PairingCode>();
    final subscription = container.listen(pairingOfferProvider, (_, next) {
      if (next != null) offered.complete(next);
    });
    container.read(pairingOfferProvider.notifier).generate();
    final offer = await offered.future.timeout(const Duration(seconds: 5));
    expect(offer.code, '123456');
    expect(offer.qrPayload, contains('123456'));

    Future<void> presence(int pairedAt) async {
      client.eventController.add(
        ZoraEvent(
          eventId: 'presence-$pairedAt',
          type: 'device.list_response',
          seq: 0,
          createdAt: issued + 10,
          source: 'system',
          scope: 'remote',
          payload: {
            'clients': [
              {'clientId': 'phone', 'pairedAt': pairedAt},
            ],
          },
        ),
      );
      await pumpEventQueue();
    }

    await presence(issued - 1);
    expect(subscription.read(), offer);
    await presence(issued + 1);
    expect(subscription.read(), isNull);
    expect(read().clients.single['clientId'], 'phone');
  });

  test('device.paired persists token onto AgentClient', () async {
    client.eventController.add(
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
    expect(read().isPaired, isTrue);
    expect(client.isPaired, isTrue);
    expect(client.targetDeviceId, 'node_abc');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(DevicesRepository.tokenKey), 'tok_abc');
  });
}
