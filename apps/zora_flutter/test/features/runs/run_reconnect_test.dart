import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/features/runs/run_providers.dart';
import 'package:zora_flutter/features/runs/thread_timeline.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'manual reconnect reconciles the replay tail and selected thread',
    () async {
      const timeout = Duration(seconds: 5);
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final sockets = StreamIterator(
        server.asyncMap((request) => WebSocketTransformer.upgrade(request)),
      );
      final commands = StreamController<Map<String, dynamic>>.broadcast();
      final sent = <String>[];
      final client = AgentClient()..debugReset();
      final container = ProviderContainer.test(
        overrides: [agentTransportProvider.overrideWithValue(client)],
      );
      addTearDown(() async {
        client.debugReset();
        await sockets.cancel();
        await server.close(force: true);
        await commands.close();
      });

      Future<WebSocket> accept() async {
        expect(await sockets.moveNext().timeout(timeout), isTrue);
        final peer = sockets.current;
        peer.listen((frame) {
          final command = jsonDecode(frame as String) as Map<String, dynamic>;
          sent.add(command['type'] as String);
          commands.add(command);
        });
        return peer;
      }

      Future<Map<String, dynamic>> nextCommand(String type) => commands.stream
          .firstWhere((cmd) => cmd['type'] == type)
          .timeout(timeout);

      Future<RunsSnapshot> until(bool Function(RunsSnapshot) matches) async {
        final done = Completer<RunsSnapshot>();
        final subscription = container.listen(runProjectionProvider, (_, next) {
          if (!done.isCompleted && matches(next)) done.complete(next);
        }, fireImmediately: true);
        try {
          return await done.future.timeout(timeout);
        } finally {
          subscription.close();
        }
      }

      void send(
        WebSocket peer,
        int seq,
        String type,
        Map<String, Object?> payload, {
        String? replayId,
      }) {
        peer.add(
          jsonEncode({
            'timestamp': seq + 1,
            'metadata': {
              'eventId': seq == 0 ? type : 'event-$seq',
              'seq': seq,
              'scope': 'local',
              'source': seq == 0 ? 'system' : 'agent',
              if (seq > 0) 'runSeq': 1,
              if (seq > 0 && type != 'run.started') ...{
                'runId': 'r',
                'threadId': 't',
              },
              if (replayId != null) ...{
                'isReplay': true,
                'commandId': replayId,
              },
            },
            if (type == 'run.started') ...{
              'type': 'RUN_STARTED',
              'runId': 'r',
              'threadId': 't',
            } else if (type == 'message.delta') ...{
              'type': 'TEXT_MESSAGE_CONTENT',
              'messageId': payload['message_id'],
              'delta': payload['delta'],
            } else ...{
              'type': 'CUSTOM',
              'name': type,
              'value': payload,
            },
          }),
        );
      }

      container.read(runProjectionProvider.notifier).start();
      client.connect(url: 'ws://127.0.0.1:${server.port}');
      final first = await accept();
      await until((state) => state.connected);
      final pageRequest = nextCommand('thread.messages');
      send(first, 1, 'run.started', {});
      send(first, 2, 'message.delta', {'message_id': 'm', 'delta': 'hello'});
      final page = await pageRequest;
      expect(page['payload'], {'thread_id': 't'});
      send(first, 0, 'thread.messages_response', {
        'command_id': page['command_id'] as String,
        'thread_id': 't',
        'messages': [],
        'has_more': false,
        'next_before_id': null,
      });
      final live = await until(
        (state) =>
            state.byThread['t']?.history == HistoryPageState.loaded &&
            state.byThread['t']?.runs['r']?.cursor == 2,
      );
      expect(live.timelineFor('t').messages['m'], 'hello');
      expect(live.canSend, isFalse);
      await first.close().timeout(timeout);
      await until(
        (state) =>
            !state.connected &&
            state.byThread['t']?.runs['r']?.phase == RunSyncPhase.stale,
      );

      final listRequest = nextCommand('thread.list');
      final replayRequest = nextCommand('events.replay');
      client.connect();
      final second = await accept();
      final list = await listRequest;
      final replay = await replayRequest;
      expect(replay['payload'], {
        'run_id': 'r',
        'replay_version': 2,
        'from_seq': 3,
      });
      final commandId = replay['command_id'] as String;
      send(second, 3, 'message.delta', {
        'message_id': 'm',
        'delta': ' world',
      }, replayId: commandId);
      send(second, 4, 'run.completed', {
        'status': 'completed',
      }, replayId: commandId);
      final pending = await until(
        (state) => state.byThread['t']?.runs['r']?.cursor == 4,
      );
      expect(pending.canSend, isFalse);
      send(second, 0, 'events.replay_response', {
        'run_id': 'r',
        'command_id': commandId,
        'ok': true,
        'from_seq': 3,
        'through_seq': 4,
        'high_watermark': 4,
        'last_returned_seq': 4,
        'next_from_seq': 5,
        'returned_count': 2,
        'has_more': false,
      });
      final replayed = await until(
        (state) => state.byThread['t']?.runs['r']?.phase == RunSyncPhase.ready,
      );
      expect(replayed.canSend, isFalse);
      final newestRequest = nextCommand('thread.messages');
      send(second, 0, 'thread.list_response', {
        'command_id': list['command_id'] as String,
        'threads': [
          {
            'id': 't',
            'active_run_id': null,
            'latest_run_id': 'r',
            'latest_run_seq': 1,
            'status': 'completed',
          },
        ],
      });
      final newest = await newestRequest;
      expect(newest['payload'], {'thread_id': 't'});
      expect(newest['command_id'], isNot(page['command_id']));
      expect(container.read(runProjectionProvider).canSend, isFalse);
      send(second, 0, 'thread.messages_response', {
        'command_id': newest['command_id'],
        'thread_id': 't',
        'messages': [
          {
            'thread_id': 't',
            'run_id': 'r',
            'run_seq': 1,
            'id': 'm',
            'role': 'assistant',
            'created_at': 4,
            'content_json': [
              {'id': 'm', 'role': 'assistant', 'content': 'hello world'},
            ],
          },
        ],
        'has_more': false,
      });
      final restored = await until((state) => state.canSend);
      expect(restored.scope, live.scope);
      expect(restored.selectedThreadId, 't');
      expect(restored.canSend, isTrue);
      expect(restored.byThread['t']!.runs['r']!.cursor, 4);
      expect(restored.timelineFor('t').events.single.seq, 0);
      expect(restored.timelineFor('t').messages['m'], 'hello world');
      expect(restored.timelineFor('t').runStatus, 'completed');
      expect(restored.workspace.threads.single['status'], 'completed');
      expect(restored.workspace.threads.single['active_run_id'], isNull);

      // Drain earlier outbound frames in wire order before counting requests.
      final barrier = nextCommand('run.list');
      client.fetchRuns('t');
      await barrier;
      expect(sent.where((type) => type == 'events.replay'), hasLength(1));
      expect(sent.where((type) => type == 'thread.messages'), hasLength(2));
      expect(sent, isNot(contains('run.create')));
      expect(sent, isNot(contains('device.command')));
      await second.close().timeout(timeout);
      await until((state) => !state.connected);

      // The idle thread was deleted elsewhere while this client was offline.
      final refresh = nextCommand('thread.list');
      client.connect();
      final third = await accept();
      final latest = await refresh;
      expect(latest['command_id'], isNot(list['command_id']));
      final vm = container.read(runBindingProvider).viewModel;
      expect(vm.canSend, isFalse);
      vm.createRun('before refresh', threadId: 't');
      send(third, 0, 'thread.list_response', {
        'command_id': latest['command_id'] as String,
        'threads': [],
      });
      final removed = await until((state) => state.selectedThreadId == null);
      expect(removed.workspace.threads, isEmpty);
      expect(removed.byThread, isNot(contains('t')));
      vm.createRun('stale action', threadId: 't');
      final drained = nextCommand('run.list');
      client.fetchRuns('barrier');
      await drained;
      expect(sent, isNot(contains('run.create')));
      expect(sent, isNot(contains('device.command')));
      await third.close().timeout(timeout);
    },
  );
}
