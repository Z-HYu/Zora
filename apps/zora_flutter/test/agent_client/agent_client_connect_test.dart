import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/agent_client/agent_transport.dart';
import 'package:zora_flutter/agent_client/command_envelope.dart';
import 'package:zora_flutter/features/devices/devices_repository.dart';
import 'package:zora_flutter/features/devices/devices_view_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(AgentClient().debugReset);
  tearDown(AgentClient().debugReset);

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
    final statusChanges = AgentClient().connectionStatus.listen(statuses.add);
    addTearDown(changes.cancel);
    addTearDown(statusChanges.cancel);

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
    client.fetchThreads(commandId: 'sidebar');
    client.createThread('t', title: 'chat');
    client.renameThread('t', 'topic');
    client.fetchThreadMessages('t', beforeId: 'm', commandId: 'messages-page');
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
    expect(commands[0]['command_id'], 'sidebar');
    expect(commands[1]['payload'], {'thread_id': 't', 'title': 'chat'});
    expect(commands[2]['payload'], {'thread_id': 't', 'title': 'topic'});
    expect(commands[3]['command_id'], 'messages-page');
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

  test(
    'a failed handshake and a closed socket both wait for manual retry',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final accepted = Completer<WebSocket>();
      var attempts = 0;
      server.listen((request) async {
        if (++attempts == 1) {
          request.response.statusCode = HttpStatus.forbidden;
          await request.response.close();
          return;
        }
        final peer = await WebSocketTransformer.upgrade(request);
        peer.listen((_) {});
        if (!accepted.isCompleted) accepted.complete(peer);
      });

      final client = AgentClient();
      final url = 'ws://127.0.0.1:${server.port}';
      final statuses = <bool>[];
      final subscription = client.connectionStatus.listen(statuses.add);
      addTearDown(subscription.cancel);
      client.connect(url: url);
      expect(client.connection, (url: url, phase: ConnectionPhase.connecting));
      await waitUntil(() => statuses.isNotEmpty);
      expect(statuses, [false]);
      expect(client.connection, (
        url: url,
        phase: ConnectionPhase.disconnected,
      ));

      client.connect();
      final peer = await accepted.future.timeout(const Duration(seconds: 3));
      await waitUntil(() => client.isConnected);
      expect(client.connection, (url: url, phase: ConnectionPhase.connected));
      await peer.close();
      await waitUntil(() => statuses.length >= 3);
      expect(client.connection, (
        url: url,
        phase: ConnectionPhase.disconnected,
      ));
      // Observe past the previous three-second automatic retry interval.
      await Future<void>.delayed(const Duration(milliseconds: 3200));
      expect(client.isConnected, isFalse);
      expect(statuses, [false, true, false]);
      expect(attempts, 2);
    },
  );

  test(
    'the run scope survives reconnects but not a different identity',
    () async {
      final client = AgentClient();
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final peers = <WebSocket>[];
      server.listen((request) async {
        final peer = await WebSocketTransformer.upgrade(request);
        peers.add(peer);
        peer.listen((_) {});
      });
      final url = 'ws://127.0.0.1:${server.port}';
      final initial = client.runScope;
      client.connect(url: url);
      await waitUntil(() => client.isConnected);
      final local = client.runScope;
      expect(local, isNot(initial));
      client.connect(url: '$url/');
      await waitUntil(() => client.isConnected && peers.length == 2);
      expect(client.runScope, local);

      final status = client.connectionStatus.first;
      client.setPairing(
        clientId: 'phone',
        token: 'private-token',
        deviceId: 'node',
        pairedOn: client.connectionOrigin,
      );
      expect(await status, isTrue);
      final paired = client.runScope;
      expect(paired, isNot(local));
      expect(paired.toString(), isNot(contains('private-token')));
      client.setPairing(
        clientId: 'phone',
        token: 'private-token',
        deviceId: 'node',
      );
      expect(client.runScope, paired);
      final disconnected = client.connectionStatus.first;
      client.clearPairing(clientId: 'phone');
      expect(await disconnected, isFalse);
      expect(client.isConnected, isFalse);
      expect(client.runScope, isNot(paired));
      expect(client.runScope, isNot(local));
      final unpaired = client.runScope;
      client.setActor('different');
      expect(client.runScope, isNot(unpaired));
    },
  );

  test('renewing a pairing keeps the socket that confirmed it', () async {
    SharedPreferences.setMockInitialValues({
      DevicesRepository.clientIdKey: 'phone',
    });
    final client = AgentClient();
    client.setPairing(clientId: 'phone', token: 'old', deviceId: 'node');
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final url = 'ws://127.0.0.1:${server.port}';
    final peers = <WebSocket>[];
    final tokens = <String>[];
    server.listen((request) async {
      final peer = await WebSocketTransformer.upgrade(request);
      peers.add(peer);
      peer.listen((frame) {
        final command = jsonDecode(frame as String);
        if (command['type'] == 'device.hello') {
          tokens.add(command['payload']['token'] as String);
        }
      });
    });
    client.connect(url: url);
    await waitUntil(() => tokens.isNotEmpty);
    final vm = DevicesViewModel();
    addTearDown(vm.dispose);
    final previous = client.runScope;
    peers.single.add(
      jsonEncode({
        'event_id': 'renewed',
        'type': 'device.paired',
        'seq': 0,
        'created_at': 1,
        'source': 'system',
        'scope': 'remote',
        'payload': {
          'ok': true,
          'client_id': 'phone',
          'device_id': 'node',
          'token': 'new',
          'url': url,
        },
      }),
    );
    await waitUntil(() => client.runScope != previous);
    expect(client.isConnected, isTrue);
    await waitUntil(() => tokens.length == 2);
    expect(tokens, ['old', 'new']);
    expect(peers, hasLength(1));
    await vm.forgetPairing();
    expect(client.isConnected, isFalse);
  });

  test('a pending pairing cannot adopt a replacement socket', () async {
    SharedPreferences.setMockInitialValues({
      DevicesRepository.clientIdKey: 'phone',
    });
    final client = AgentClient();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      final peer = await WebSocketTransformer.upgrade(request);
      peer.listen((_) {});
    });
    client.connect(url: 'ws://127.0.0.1:${server.port}');
    await waitUntil(() => client.isConnected);
    final scope = client.runScope;
    final save = DevicesRepository(client: client)
        .savePairing(token: 'stale', deviceId: 'node');
    client.connect();
    await save;
    await waitUntil(() => client.isConnected);
    expect(client.runScope, scope);
    expect(client.isPaired, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(DevicesRepository.tokenKey), isNull);
  });

  test('a paused listener drops queued frames from an old socket', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    var count = 0;
    server.listen((request) async {
      final peer = await WebSocketTransformer.upgrade(request);
      peer.listen((_) {});
      peer.add(
        jsonEncode({
          'event_id': 'event-${++count}',
          'type': 'thread.list_response',
          'seq': 0,
          'created_at': 1,
          'scope': 'local',
          'source': 'system',
          'payload': {'threads': []},
        }),
      );
    });
    final client = AgentClient();
    final received = <String>[];
    final subscription = client.events.listen(
      (event) => received.add(event.eventId),
    );
    addTearDown(subscription.cancel);
    subscription.pause();
    final statuses = <bool>[];
    final connections = client.connectionStatus.listen(statuses.add)..pause();
    addTearDown(connections.cancel);
    final first = client.events.first;
    client.connect(url: 'ws://127.0.0.1:${server.port}');
    expect((await first).eventId, 'event-1');
    final second = client.events.first;
    client.connect();
    expect((await second).eventId, 'event-2');
    subscription.resume();
    connections.resume();
    await waitUntil(() => received.isNotEmpty && statuses.contains(true));
    expect(received, ['event-2']);
    expect(statuses, [false, true]);
  });

  test('changing the local actor retires the previous pairing', () {
    final client = AgentClient();
    client.setPairing(clientId: 'a', token: 'old', deviceId: 'remote');
    final previous = client.runScope;
    client.setPairing(clientId: 'a', token: 'renewed', deviceId: 'remote');
    expect(client.runScope, isNot(previous));
    client.setActor('b');
    expect(client.isPaired, isFalse);
    expect(client.actorId, 'b');
    expect(client.targetDeviceId, 'device_local');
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
