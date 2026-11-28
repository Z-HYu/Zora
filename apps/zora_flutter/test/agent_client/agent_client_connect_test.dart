import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/agent_client/command_envelope.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    AgentClient.autoReconnect = false;
    AgentClient().debugReset();
  });

  tearDown(() {
    AgentClient().debugReset();
    AgentClient.autoReconnect = true;
  });

  Future<void> waitUntil(bool Function() ok, {Duration timeout = const Duration(seconds: 3)}) async {
    final end = DateTime.now().add(timeout);
    while (!ok()) {
      if (DateTime.now().isAfter(end)) {
        fail('timed out waiting for condition');
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  test('stale handshake does not replace a newer connection', () async {
    final slowReady = Completer<HttpRequest>();
    final slow = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    slow.listen((req) {
      if (!slowReady.isCompleted) slowReady.complete(req);
    });

    final fastMessages = <String>[];
    final fastConnected = Completer<void>();
    final fast = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    fast.listen((req) async {
      final socket = await WebSocketTransformer.upgrade(req);
      socket.listen((data) {
        fastMessages.add(data as String);
      });
      if (!fastConnected.isCompleted) fastConnected.complete();
    });

    addTearDown(() async {
      AgentClient().debugReset();
      await slow.close(force: true);
      await fast.close(force: true);
    });

    AgentClient().connect(url: 'ws://127.0.0.1:${slow.port}');
    final held = await slowReady.future.timeout(const Duration(seconds: 2));

    AgentClient().connect(url: 'ws://127.0.0.1:${fast.port}');
    await fastConnected.future.timeout(const Duration(seconds: 2));
    await waitUntil(() => AgentClient().isConnected);

    expect(AgentClient().serverUrl, contains('${fast.port}'));

    await WebSocketTransformer.upgrade(held);
    await Future<void>.delayed(const Duration(milliseconds: 80));

    expect(AgentClient().isConnected, isTrue);
    expect(AgentClient().serverUrl, contains('${fast.port}'));

    final sent = AgentClient().sendCommand(
      type: 'ping',
      actorId: 'a',
      targetDeviceId: 'b',
      payload: {'n': 1},
    );
    expect(sent, isTrue);
    await waitUntil(() => fastMessages.isNotEmpty);
    expect(fastMessages.single, contains('"type":"ping"'));
  });

  test('createRun returns false when the socket is down', () async {
    final nodePub = await CommandEnvelope.publicEcdhKeyHexFromSeed(
      List<int>.filled(32, 4),
    );
    AgentClient().setPairing(
      clientId: 'phone_1',
      token: 'tok',
      deviceId: 'node_abc',
      signingSeed: List<int>.filled(32, 1),
      ecdhSeed: List<int>.filled(32, 3),
      nodeEcdhPublicKey: hexToBytes(nodePub),
    );
    final sent = await AgentClient().createRun('hello');
    expect(sent, isFalse);
  });
}
