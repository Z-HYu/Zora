import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/agent_client/agent_transport.dart';
import 'package:zora_flutter/agent_client/command_envelope.dart';
import 'package:zora_flutter/features/devices/devices_repository.dart';
import 'package:zora_flutter/features/devices/devices_providers.dart';

class _DeferredPairingKeys extends DevicesRepository {
  _DeferredPairingKeys({required super.client, required super.preferences});
  final preparing = Completer<void>();
  final resume = Completer<void>();

  @override
  Future<List<int>> ensureSigningSeed() async {
    if (!preparing.isCompleted) {
      preparing.complete();
      await resume.future;
    }
    return super.ensureSigningSeed();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AgentClient client;

  Future<ProviderContainer> deviceContainer({
    DevicesRepository? repository,
  }) async {
    final container = ProviderContainer(
      overrides: [
        agentTransportProvider.overrideWithValue(client),
        sharedPreferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
        if (repository != null)
          devicesRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    container.read(deviceSessionProvider);
    return container;
  }

  setUp(() {
    client = AgentClient();
    addTearDown(client.dispose);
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

  test('two clients isolate pairing, events and socket lifetime', () async {
    final first = client;
    final second = AgentClient();
    addTearDown(second.dispose);
    first.setPairing(clientId: 'phone', token: 'private', deviceId: 'node');
    expect(second.isPaired, isFalse);
    expect(second.runScope, isNot(first.runScope));

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final requests = <Map<String, dynamic>>[];
    server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      socket.listen((frame) {
        final command = jsonDecode(frame as String) as Map<String, dynamic>;
        requests.add(command);
        if (command['type'] != 'thread.list') return;
        socket.add(
          jsonEncode({
            'type': 'CUSTOM',
            'name': 'thread.list_response',
            'timestamp': 1,
            'metadata': {
              'eventId': command['command_id'],
              'seq': 0,
              'scope': 'local',
              'source': 'system',
            },
            'value': {'threads': []},
          }),
        );
      });
    });
    final url = 'ws://127.0.0.1:${server.port}';
    final firstEvents = <ZoraEvent>[];
    final listener = first.events.listen(firstEvents.add);
    addTearDown(listener.cancel);
    first.setLocale('zh');
    first.connect(url: url);
    await waitUntil(() => requests.isNotEmpty);
    expect(requests.single['type'], 'device.hello');
    expect(requests.single['locale'], 'zh');
    second.connect(url: url);
    await waitUntil(() => second.isConnected);
    expect(first.isConnected, isTrue);
    final scope = second.runScope;
    for (final id in ['before', 'after']) {
      if (id == 'after') first.dispose();
      final locale = id == 'before' ? 'en' : 'zh';
      second.setLocale(locale);
      final reply = second.events.first;
      second.fetchThreads(commandId: id);
      expect((await reply.timeout(const Duration(seconds: 3))).eventId, id);
      expect(requests.last['actor_id'], 'user_local');
      expect(requests.last['locale'], locale);
      expect(second.runScope, scope);
      expect(firstEvents, isEmpty);
    }
    expect(requests.map((request) => request['type']), [
      'device.hello',
      'thread.list',
      'thread.list',
    ]);
  });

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
      await slow.close(force: true);
      await fast.close(force: true);
    });

    final snapshots = <AgentConnection>[];
    final statuses = <bool>[];
    final changes = client.connectionChanges.listen(snapshots.add);
    final statusChanges = client.connectionStatus.listen(statuses.add);
    addTearDown(changes.cancel);
    addTearDown(statusChanges.cancel);

    client.connect(url: 'ws://127.0.0.1:${slow.port}');
    final held = await slowReady.future.timeout(const Duration(seconds: 2));

    client.connect(url: 'ws://127.0.0.1:${fast.port}');
    await fastConnected.future.timeout(const Duration(seconds: 2));
    await waitUntil(() => client.isConnected);

    expect(client.serverUrl, contains('${fast.port}'));

    await WebSocketTransformer.upgrade(held);
    await Future<void>.delayed(const Duration(milliseconds: 80));

    expect(client.isConnected, isTrue);
    expect(client.serverUrl, contains('${fast.port}'));

    expect(snapshots, [
      (url: 'ws://127.0.0.1:${slow.port}', phase: ConnectionPhase.connecting),
      (url: 'ws://127.0.0.1:${fast.port}', phase: ConnectionPhase.connecting),
      (url: 'ws://127.0.0.1:${fast.port}', phase: ConnectionPhase.connected),
    ]);
    expect(statuses, [true]);

    final sent = client.sendCommand(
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
    client.connect(url: 'ws://127.0.0.1:${server.port}');
    await waitUntil(() => client.isConnected);
    client.fetchThreads(commandId: 'sidebar');
    expect(
      await client.createThread('t', title: 'chat', commandId: 'new'),
      isTrue,
    );
    expect(
      await client.renameThread('t', 'topic', commandId: 'rename'),
      isTrue,
    );
    client.fetchThreadMessages('t', beforeId: 'm', commandId: 'messages-page');
    client.fetchRuns('t');
    expect(
      await client.createRun(
        'hello',
        threadId: 't',
        runId: 'r',
        commandId: 'start',
      ),
      isTrue,
    );
    client.replayRun('r', commandId: 'page', fromSeq: 1, throughSeq: 15);
    expect(
      await client.resolveApproval(
        'a',
        'approved',
        runId: 'r',
        toolCallId: 'tool',
        commandId: 'approve',
      ),
      isTrue,
    );
    expect(await client.cancelRun('r', commandId: 'cancel'), isTrue);
    expect(await client.resumeRun('r', commandId: 'resume'), isTrue);
    expect(await client.deleteThread('t', commandId: 'delete'), isTrue);
    expect(await client.pauseRun('r', commandId: 'pause'), isTrue);
    expect(await client.setRunModel('r', 'model', commandId: 'change'), isTrue);
    client.fetchPendingApprovals(commandId: 'approvals');
    await waitUntil(() => commands.length == 14);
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
      'run.pause',
      'run.model.set',
      'approval.list',
    ]);
    expect(commands.map((cmd) => cmd['command_id']), [
      'sidebar',
      'new',
      'rename',
      'messages-page',
      isNotEmpty,
      'start',
      'page',
      'approve',
      'cancel',
      'resume',
      'delete',
      'pause',
      'change',
      'approvals',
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
    expect(commands[11]['payload'], {'run_id': 'r'});
    expect(commands[12]['payload'], {'run_id': 'r', 'model_id': 'model'});
  });

  test(
    'offline mutation dispatch returns false without a synthetic receipt',
    () async {
      final replies = <ZoraEvent>[];
      final subscription = client.events.listen(replies.add);
      addTearDown(subscription.cancel);
      final sent = await Future.wait([
        client.createThread('t'),
        client.renameThread('t', 'new title'),
        client.deleteThread('t'),
        client.createRun('prompt', runId: 'r', threadId: 't'),
        client.cancelRun('r'),
        client.pauseRun('r'),
        client.resumeRun('r'),
        client.setRunModel('r', 'model'),
        client.resolveApproval('a', 'denied', runId: 'r', toolCallId: 'tool'),
      ]);
      expect(sent, everyElement(isFalse));
      expect(replies, isEmpty);
    },
  );

  test(
    'paired controls use authenticated socket commands and retain IDs',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final requests = <Map<String, dynamic>>[];
      server.listen((request) async {
        final socket = await WebSocketTransformer.upgrade(request);
        socket.listen((frame) {
          final command = jsonDecode(frame as String) as Map<String, dynamic>;
          requests.add(command);
          if (command['type'] == 'device.hello') {
            socket.add(
              jsonEncode({
                'type': 'CUSTOM',
                'name': 'device.hello_ok',
                'timestamp': 1,
                'metadata': {
                  'eventId': 'identified',
                  'seq': 0,
                  'scope': 'remote',
                  'source': 'system',
                },
                'value': {
                  'ok': true,
                  'client_id': 'phone',
                  'device_id': 'node',
                },
              }),
            );
          }
        });
      });
      client.setPairing(
        clientId: 'phone',
        token: 'test-token',
        deviceId: 'node',
      );
      final hello = client.events.first;
      client.connect(url: 'ws://127.0.0.1:${server.port}');
      expect(
        (await hello.timeout(const Duration(seconds: 5))).type,
        'device.hello_ok',
      );
      await client.createThread('t', commandId: 'new');
      await client.renameThread('t', 'topic', commandId: 'rename');
      await client.pauseRun('r', commandId: 'pause');
      await client.setRunModel('r', 'm', commandId: 'model');
      await client.resumeRun('r', commandId: 'resume');
      client.fetchPendingApprovals(commandId: 'list');
      await client.resolveApproval(
        'a',
        'approved',
        runId: 'r',
        toolCallId: 'tool',
        commandId: 'resolve',
      );
      await client.cancelRun('r', commandId: 'cancel');
      await client.deleteThread('t', commandId: 'delete');
      await waitUntil(() => requests.length >= 10);
      expect(requests.first['type'], 'device.hello');
      expect(
        requests
            .skip(1)
            .map((request) => (request['type'], request['command_id'])),
        [
          ('thread.create', 'new'),
          ('thread.rename', 'rename'),
          ('run.pause', 'pause'),
          ('run.model.set', 'model'),
          ('run.resume', 'resume'),
          ('approval.list', 'list'),
          ('approval.resolve', 'resolve'),
          ('run.cancel', 'cancel'),
          ('thread.delete', 'delete'),
        ],
      );
      for (final command in requests.skip(1)) {
        expect(command['actor_id'], 'phone');
        expect(command['target_device_id'], 'node');
      }
    },
  );

  for (final version in [1, 2]) {
    test(
      'paired V$version preserves the operation ID through dispatch and receipts',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        final commands = <Map<String, dynamic>>[];
        server.listen((request) async {
          final peer = await WebSocketTransformer.upgrade(request);
          peer.listen((frame) {
            final command = jsonDecode(frame as String) as Map<String, dynamic>;
            if (command['type'] != 'device.command') return;
            commands.add(command);
            final type = [
              'command.ack',
              'error',
              'device.command_rejected',
            ][commands.length - 1];
            peer.add(
              jsonEncode({
                'type': 'CUSTOM',
                'name': type,
                'timestamp': 42,
                'metadata': {
                  'eventId': type,
                  'seq': 0,
                  'scope': 'remote',
                  'source': 'system',
                },
                'value': {
                  'command_id': command['command_id'],
                  'command_type': type == 'device.command_rejected'
                      ? 'device.command'
                      : 'run.create',
                  'run_id': command['payload']['runId'],
                  'thread_id': 't',
                  if (type == 'error') 'code': 'COMMAND_OUTCOME_UNKNOWN',
                  if (type == 'device.command_rejected') 'error': 'not_paired',
                },
              }),
            );
          });
        });
        client.setPairing(
          clientId: 'phone',
          token: 'test-token',
          deviceId: 'node',
          signingSeed: version == 2 ? List.filled(32, 1) : null,
          ecdhSeed: version == 2 ? List.filled(32, 2) : null,
          nodeEcdhPublicKey: version == 2
              ? hexToBytes(
                  await CommandEnvelope.publicEcdhKeyHexFromSeed(
                    List.filled(32, 3),
                  ),
                )
              : null,
        );
        client.connect(url: 'ws://127.0.0.1:${server.port}');
        await waitUntil(() => client.isConnected);
        final events = client.events
            .take(3)
            .toList()
            .timeout(const Duration(seconds: 5));
        client.setLocale('en');
        for (final id in ['submit', 'unknown', null]) {
          expect(
            await client.createRun(
              'hello',
              runId: 'r-$id',
              threadId: 't',
              commandId: id,
            ),
            isTrue,
          );
        }
        final replies = await events;
        expect(replies.map((e) => e.type), [
          'command.ack',
          'error',
          'device.command_rejected',
        ]);
        expect(replies[1].payload['code'], 'COMMAND_OUTCOME_UNKNOWN');
        expect(replies[2].payload['command_type'], 'device.command');
        expect(replies[2].payload['error'], 'not_paired');
        expect(commands.map((c) => c['command_id']), [
          'submit',
          'unknown',
          isNotEmpty,
        ]);
        for (final (index, command) in commands.indexed) {
          final payload = command['payload'] as Map;
          expect(command['locale'], 'en');
          expect(payload.containsKey('locale'), isFalse);
          expect(payload['version'] ?? 1, version);
          expect(payload['commandId'], command['command_id']);
          expect(replies[index].payload['command_id'], payload['commandId']);
          expect(replies[index].seq, 0);
        }
      },
    );
  }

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
    final container = await deviceContainer();
    final vm = container.read(deviceSessionProvider.notifier);
    final previous = client.runScope;
    peers.single.add(
      jsonEncode({
        'type': 'CUSTOM',
        'name': 'device.paired',
        'timestamp': 1,
        'metadata': {
          'eventId': 'renewed',
          'seq': 0,
          'source': 'system',
          'scope': 'remote',
        },
        'value': {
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

  test('forget requires a fresh socket and a new, explicit code', () async {
    SharedPreferences.setMockInitialValues({
      DevicesRepository.clientIdKey: 'phone',
      DevicesRepository.tokenKey: 'old',
      DevicesRepository.nodeIdKey: 'old-node',
    });
    final repository = _DeferredPairingKeys(
      client: client,
      preferences: await SharedPreferences.getInstance(),
    );
    await repository.restore();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final url = 'ws://127.0.0.1:${server.port}';
    final connections = <List<Map<String, dynamic>>>[];
    server.listen((request) async {
      final peer = await WebSocketTransformer.upgrade(request);
      final commands = <Map<String, dynamic>>[];
      connections.add(commands);
      peer.listen((frame) {
        final command = jsonDecode(frame as String) as Map<String, dynamic>;
        commands.add(command);
        if (command['type'] != 'device.pair') return;
        peer.add(
          jsonEncode({
            'type': 'CUSTOM',
            'name': 'device.paired',
            'timestamp': 1,
            'metadata': {
              'eventId': 'paired-again',
              'seq': 0,
              'source': 'system',
              'scope': 'remote',
            },
            'value': {
              'ok': true,
              'client_id': 'phone',
              'device_id': 'new-node',
              'token': 'new',
              'url': url,
            },
          }),
        );
      });
    });
    client.connect(url: url);
    await waitUntil(
      () => connections.isNotEmpty && connections.first.isNotEmpty,
    );
    final container = await deviceContainer(repository: repository);
    final vm = container.read(deviceSessionProvider.notifier);
    final oldScope = client.runScope;
    final pending = vm.submitCode('123456');
    await repository.preparing.future.timeout(const Duration(seconds: 3));
    await vm.forgetPairing();
    expect(container.read(deviceSessionProvider).isPaired, isFalse);
    expect(client.isConnected, isFalse);
    expect(client.runScope, isNot(oldScope));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(DevicesRepository.tokenKey), isNull);
    expect(connections, hasLength(1));
    expect(connections.first.first['payload']['token'], 'old');

    client.connect();
    await waitUntil(() => connections.length == 2 && client.isConnected);
    repository.resume.complete();
    await pending;
    expect(container.read(deviceSessionProvider).error, isNull);
    expect(container.read(deviceSessionProvider).isPaired, isFalse);
    await vm.submitCode('654321');
    await waitUntil(
      () => connections.last.any((c) => c['type'] == 'device.hello'),
    );
    final pairing = connections.last
        .where((c) => c['type'] == 'device.pair')
        .single;
    expect(pairing['target_device_id'], 'device_local');
    expect(pairing['payload']['code'], '654321');
    final hello = connections.last
        .where((c) => c['type'] == 'device.hello')
        .single;
    expect(hello['payload']['token'], 'new');
    expect(hello['target_device_id'], 'new-node');
    expect(container.read(deviceSessionProvider).isPaired, isTrue);
    expect(container.read(deviceSessionProvider).error, isNull);
    expect(prefs.getString(DevicesRepository.tokenKey), 'new');
    expect(connections, hasLength(2));
  });

  test('a pending pairing cannot adopt a replacement socket', () async {
    SharedPreferences.setMockInitialValues({
      DevicesRepository.clientIdKey: 'phone',
    });
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      final peer = await WebSocketTransformer.upgrade(request);
      peer.listen((_) {});
    });
    client.connect(url: 'ws://127.0.0.1:${server.port}');
    await waitUntil(() => client.isConnected);
    final scope = client.runScope;
    final save = DevicesRepository(
      client: client,
      preferences: await SharedPreferences.getInstance(),
    ).savePairing(token: 'stale', deviceId: 'node');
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
          'type': 'CUSTOM',
          'name': 'thread.list_response',
          'timestamp': 1,
          'metadata': {
            'eventId': 'event-${++count}',
            'seq': 0,
            'scope': 'local',
            'source': 'system',
          },
          'value': {'threads': []},
        }),
      );
    });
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
    client.setPairing(
      clientId: 'phone_1',
      token: 'tok',
      deviceId: 'node_abc',
      signingSeed: List<int>.filled(32, 1),
      ecdhSeed: List<int>.filled(32, 3),
      nodeEcdhPublicKey: hexToBytes(nodePub),
    );
    final sent = await client.createRun(
      'hello',
      threadId: 'thread',
      runId: 'run',
    );
    expect(sent, isFalse);
  });
}
