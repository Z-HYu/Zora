// Run from apps/zora_flutter with Bun on PATH:
// flutter test --no-pub tool/run_commands_smoke_test.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/app/runtime_events.dart';
import 'package:zora_flutter/features/settings/settings_providers.dart';
import 'package:zora_flutter/features/runs/run_providers.dart';

Future<void> _until(String condition, bool Function() ready) async {
  final clock = Stopwatch()..start();
  while (!ready()) {
    if (clock.elapsed > const Duration(seconds: 8)) {
      fail('Timed out waiting for $condition');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

Future<String> _startRuntime() async {
  final home = await Directory.systemTemp.createTemp('zora-commands-');
  addTearDown(() => home.delete(recursive: true));
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  final runtime = await Process.start(
    'bun',
    ['--no-install', '--no-env-file', 'src/index.ts'],
    workingDirectory: '../../core/zora_agent',
    includeParentEnvironment: false,
    environment: {
      'PATH': Platform.environment['PATH']!,
      'HOME': home.path,
      'ZORA_HOME': home.path,
      'ZORA_WORKSPACE': '${home.path}/workspace',
      'ZORA_BIND_HOST': '127.0.0.1',
      'ZORA_AGENT_PORT': '$port',
      'NODE_ENV': 'test',
    },
  );
  addTearDown(() async {
    runtime.kill();
    await runtime.exitCode.timeout(
      const Duration(seconds: 3),
      onTimeout: () {
        runtime.kill(ProcessSignal.sigkill);
        return runtime.exitCode;
      },
    );
  });
  unawaited(runtime.stdout.drain<void>());
  runtime.stderr.listen(stderr.add);
  final lock = File('${home.path}/state/agent.lock');
  await _until('the isolated Runtime lock', lock.existsSync);
  final owner = jsonDecode(await lock.readAsString()) as Map;
  expect(owner['pid'], runtime.pid);
  expect(owner['port'], port);
  return 'ws://127.0.0.1:$port';
}

void main() {
  test(
    'real Runtime confirms two turns, rejects invalid input and deletes',
    () async {
      final url = await _startRuntime();
      final client = AgentClient();
      addTearDown(client.dispose);
      final container = ProviderContainer(
        overrides: [agentTransportProvider.overrideWithValue(client)],
      );
      addTearDown(container.dispose);
      container.read(modelCatalogProvider);
      final events = container.read(runtimeEventsProvider).events;
      final projection = container.read(runProjectionProvider.notifier)
        ..start();
      final accepted = <String, String>{};
      final receipts = events.listen((event) {
        if (event.seq == 0 &&
            event.type == 'command.ack' &&
            event.payload['command_type'] == 'run.create') {
          accepted[event.payload['command_id']] = event.payload['run_id'];
        }
      });
      addTearDown(receipts.cancel);
      RunsSnapshot read() => container.read(runProjectionProvider);
      client.connect(url: url);
      await _until('loopback connection', () => read().connected);

      // The production catalog and the Runs coordinator share one subscription.
      // Exercise successful and rejected responses without contacting a model.
      for (final (type, reply) in const [
        ('model.list', 'model.list_response'),
        ('model.test', 'model.test_response'),
        ('model.update', 'model.add_response'),
      ]) {
        final id = const Uuid().v4();
        final response = events.firstWhere(
          (event) => event.type == reply && event.payload['command_id'] == id,
        );
        expect(
          client.sendCommand(
            type: type,
            commandId: id,
            actorId: client.actorId,
            targetDeviceId: client.targetDeviceId,
            payload: {},
          ),
          isTrue,
        );
        final result = await response.timeout(const Duration(seconds: 5));
        if (type == 'model.list') {
          expect(
            container.read(modelCatalogProvider).rows,
            result.payload['models'],
          );
        } else {
          expect(result.payload['ok'], isFalse);
        }
      }

      void submit({List<Map<String, dynamic>>? input}) => projection.submit(
        'Hello Zora',
        threadId: read().selectedThreadId,
        modelId: 'mock-backend',
        input: input,
        skillSelection: null,
        privacyMode: 'local_only',
        echo: const {},
      );

      final runs = <String>[];
      String? thread;
      for (var turn = 1; turn <= 2; turn++) {
        submit();
        final op = read().operations.values.single;
        thread ??= op.threadId;
        expect(op.threadId, thread);
        expect(runs, isNot(contains(op.runId)));
        runs.add(op.runId!);
        final id = op.threadId;
        expect(read().timelineFor(id).pendingTurn?.commandId, op.commandId);
        expect(read().timelineFor(id).messages, hasLength((turn - 1) * 2));
        await _until('turn $turn completion', () {
          final state = read();
          final events = state.timelineFor(id).events;
          return state.canSend &&
              state.operations.isEmpty &&
              events.any(
                (e) => e.runId == op.runId && e.type == 'run.completed',
              );
        });
        expect(accepted[op.commandId], op.runId);
        final history = read().timelineFor(id);
        expect(history.pendingTurn, isNull);
        expect(history.messages, hasLength(turn * 2));
        expect(
          history.messages.values.where((text) => text == 'Hello Zora'),
          hasLength(turn),
        );
        expect(
          history.events
              .where((event) => event.type == 'run.started')
              .map((event) => event.runId),
          runs,
        );
        expect(history.events.every((event) => event.seq > 0), isTrue);
      }

      final id = thread!;
      final prior = read().timelineFor(id);
      // Exercise a real protocol rejection without a mock transport or injected events.
      submit(input: const []);
      await _until(
        'Runtime rejection',
        () =>
            read().timelineFor(id).pendingTurn?.phase ==
            OperationPhase.rejected,
      );
      expect(read().timelineFor(id).events, prior.events);
      expect(read().timelineFor(id).messages, prior.messages);
      expect(accepted, hasLength(2));
      expect(read().canSend, isTrue);
      projection.deleteThread(id);
      await _until(
        'confirmed deletion',
        () =>
            read().selectedThreadId == null &&
            read().operations.isEmpty &&
            read().workspace.threads.isEmpty &&
            read().byThread.isEmpty,
      );

      // Model the ordering where a second device's in-flight send
      // reaches the Runtime after the delete transaction has committed.
      final command = const Uuid().v4();
      final run = const Uuid().v4();
      final reply = client.events.firstWhere(
        (e) => e.seq == 0 && e.payload['command_id'] == command,
      );
      expect(
        await client.createRun(
          'stale send',
          commandId: command,
          threadId: id,
          runId: run,
          modelId: 'mock-backend',
          privacyMode: 'local_only',
        ),
        isTrue,
      );
      final rejection = await reply.timeout(const Duration(seconds: 5));
      expect(rejection.type, 'error');
      expect(rejection.payload['code'], 'THREAD_DELETED');
      expect(rejection.payload['thread_id'], id);
      expect(rejection.payload['run_id'], run);
      expect(accepted, hasLength(2));
      expect(read().workspace.threads, isEmpty);
    },
  );
}
