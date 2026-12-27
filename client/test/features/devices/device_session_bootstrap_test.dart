import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/app/app_bootstrap.dart';
import 'package:zora_flutter/features/devices/devices_providers.dart';
import 'package:zora_flutter/features/devices/devices_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'cold start retires a revoked identity without opening Settings',
    () async {
      SharedPreferences.setMockInitialValues({
        DevicesRepository.clientIdKey: 'phone',
        DevicesRepository.nodeIdKey: 'desktop',
        DevicesRepository.tokenKey: 'revoked',
        DevicesRepository.nodeEcdhKey: 'ab',
      });
      final prefs = await SharedPreferences.getInstance();
      final client = AgentClient();
      await DevicesRepository(client: client, preferences: prefs).restore();
      expect(client.isPaired, isTrue);
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final sent = <String>[];
      final closed = Completer<void>();
      var attempts = 0;
      server.listen((request) async {
        attempts++;
        final socket = await WebSocketTransformer.upgrade(request);
        socket.listen(
          (frame) {
            final command = jsonDecode(frame as String);
            final type = command['type'] as String;
            sent.add(type);
            if (type == 'device.hello') {
              expect(command['payload']['token'], 'revoked');
              socket.add(
                jsonEncode({
                  'type': 'CUSTOM',
                  'name': 'device.hello_ok',
                  'timestamp': 1,
                  'metadata': {
                    'eventId': 'denied',
                    'seq': 0,
                    'source': 'system',
                    'scope': 'remote',
                  },
                  'value': {'ok': false, 'error': 'unknown_token'},
                }),
              );
            }
          },
          onDone: () {
            if (!closed.isCompleted) closed.complete();
          },
        );
      });
      final boot = AppBootstrap.initialize(
        prefs: prefs,
        transport: client,
        agentUrl: 'ws://127.0.0.1:${server.port}',
      );
      addTearDown(boot.dispose);
      final scope = client.runScope;
      await closed.future.timeout(const Duration(seconds: 5));
      await pumpEventQueue();
      final state = boot.container.read(deviceSessionProvider);
      expect(state.isPaired, isFalse);
      expect(state.isConnected, isFalse);
      expect(client.isPaired, isFalse);
      expect(client.runScope, isNot(scope));
      expect(prefs.getString(DevicesRepository.nodeIdKey), isNull);
      expect(prefs.getString(DevicesRepository.tokenKey), isNull);
      expect(prefs.getString(DevicesRepository.nodeEcdhKey), isNull);
      expect(prefs.getString(DevicesRepository.clientIdKey), 'phone');
      expect(attempts, 1);
      expect(sent.where((type) => type == 'device.hello'), hasLength(1));
      expect(sent, isNot(contains('device.pair')));
    },
  );
}
