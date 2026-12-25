import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/agent_client/agent_transport.dart';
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

  Future<void> waitUntil(
    bool Function() ok, {
    Duration timeout = const Duration(seconds: 3),
  }) async {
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

    final snapshots = <AgentConnection>[];
    final statuses = <bool>[];
    final changes = AgentClient().connectionChanges.listen(snapshots.add);
    final legacy = AgentClient().connectionStatus.listen(statuses.add);
    addTearDown(changes.cancel);
    addTearDown(legacy.cancel);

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

    expect(snapshots, [
      (url: 'ws://127.0.0.1:${slow.port}', phase: ConnectionPhase.connecting),
      (url: 'ws://127.0.0.1:${fast.port}', phase: ConnectionPhase.connecting),
      (url: 'ws://127.0.0.1:${fast.port}', phase: ConnectionPhase.connected),
    ]);
    expect(statuses, [true]);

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

  test('thread and run commands use scoped IDs, replay is V2 only', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final commands = <Map<String, dynamic>>[];
    server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      socket.listen(
        (frame) =>
            commands.add(jsonDecode(frame as String) as Map<String, dynamic>),
      );
    });
    addTearDown(() => server.close(force: true));
    final client = AgentClient();
    client.connect(url: 'ws://127.0.0.1:${server.port}');
    await waitUntil(() => client.isConnected);
    client.fetchThreads();
    client.createThread('t', title: 'chat');
    client.renameThread('t', 'topic');
    client.fetchThreadMessages('t', beforeId: 'm');
    client.fetchRuns('t');
    await client.createRun('hello', threadId: 't', runId: 'r');
    client.replayRun('r', commandId: 'page', fromSeq: 1, throughSeq: 15);
    client.resolveApproval('a', 'approved', runId: 'r', toolCallId: 'tool');
    client.cancelRun('r');
    client.resumeRun('r');
    client.deleteThread('t');
    await waitUntil(() => commands.length == 11);
    expect(commands.map((cmd) => cmd['type']), [
      'thread.list',
      'thread.create',
      'thread.rename',
      'thread.messages',
      'run.list',
      'run.create',
      'events.replay',
      'approval.resolve',
      'run.cancel',
      'run.resume',
      'thread.delete',
    ]);
    expect(commands[1]['payload'], {'thread_id': 't', 'title': 'chat'});
    expect(commands[2]['payload'], {'thread_id': 't', 'title': 'topic'});
    expect(commands[3]['payload'], {'thread_id': 't', 'before_id': 'm'});
    expect(commands[4]['payload'], {'thread_id': 't'});
    expect(commands[5]['payload'], {
      'thread_id': 't',
      'run_id': 'r',
      'privacy_mode': 'allow_cloud',
      'input': [
        {'type': 'text', 'text': 'hello'},
      ],
    });
    expect(commands[6]['command_id'], 'page');
    expect(commands[6]['payload'], {
      'replay_version': 2,
      'run_id': 'r',
      'from_seq': 1,
      'through_seq': 15,
    });
    expect(commands[7]['payload'], {
      'run_id': 'r',
      'tool_call_id': 'tool',
      'approval_id': 'a',
      'decision': 'approved',
    });
    expect(commands[8]['payload'], {'run_id': 'r'});
    expect(commands[9]['payload'], {'run_id': 'r'});
    expect(commands[10]['payload'], {'thread_id': 't'});
  });

  test('failed handshakes report whether a retry is scheduled', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) {
      request.response.statusCode = HttpStatus.forbidden;
      request.response.close();
    });
    addTearDown(() => server.close(force: true));
    final client = AgentClient();
    final url = 'ws://127.0.0.1:${server.port}';
    for (final retry in [false, true]) {
      AgentClient.autoReconnect = retry;
      final failed = client.connectionStatus.first;
      client.connect(url: url);
      expect(client.connection, (url: url, phase: ConnectionPhase.connecting));
      expect(await failed.timeout(const Duration(seconds: 3)), isFalse);
      expect(
        client.connection.phase,
        retry ? ConnectionPhase.reconnecting : ConnectionPhase.disconnected,
      );
      expect(client.isConnected, isFalse);
    }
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
    final sent = await AgentClient().createRun(
      'hello',
      threadId: 'thread',
      runId: 'run',
    );
    expect(sent, isFalse);
  });
}
