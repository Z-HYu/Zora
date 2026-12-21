import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/ui/widgets/left_navigation_rail.dart';
import 'package:zora_flutter/workspace_host/plugin_bridge.dart';
import 'package:zora_flutter/workspace_host/plugin_repository.dart';

class _Repository extends PluginRepository {
  final events = StreamController<ZoraEvent>.broadcast(sync: true);
  final states = StreamController<bool>.broadcast(sync: true);
  @override
  Stream<ZoraEvent> get updates => events.stream;
  @override
  Stream<bool> get connections => states.stream;

  final started = <String>[];
  final cancelled = <String>[];

  @override
  Future<void> start({
    required String workspaceId,
    required String taskId,
    required String actionId,
    required PluginData input,
    required String privacyMode,
  }) async {
    expect(workspaceId, 'native');
    expect(privacyMode, 'local_only');
    started.add(taskId);
  }

  @override
  void abort(String id) => cancelled.add(id);

  @override
  Future<void> cancel(String id) async => abort(id);

  void emit(String task, int seq, [String type = 'agent.delta']) {
    events.add(
      ZoraEvent(
        eventId: 'e',
        type: 'plugin.stream',
        seq: seq,
        createdAt: 0,
        source: 'system',
        scope: 'local',
        payload: {
          'type': type,
          'task_id': task,
          'text': '你好',
          'private': 'hidden',
        },
      ),
    );
  }

  @override
  void dispose() {
    events.close();
    states.close();
    super.dispose();
  }
}

void main() {
  late _Repository repo;
  late PluginBridge bridge;
  final messages = <PluginData>[];
  const action = {
    'action_id': 'translation.translate_selection',
    'input': {'text': 'Hello', 'target_language': '中文'},
  };

  void request(int id, String method, [PluginData params = const {}]) {
    bridge.receive(
      jsonEncode({
        'version': 1,
        'method': method,
        'request_id': '$id',
        'params': params,
      }),
    );
  }

  Future<void> flush() => Future<void>.delayed(Duration.zero);

  setUp(() {
    repo = _Repository();
    messages.clear();
    bridge = PluginBridge(
      workspaceId: 'native',
      repository: repo,
      privacyMode: () => 'local_only',
      reply: (m) async => messages.add(m),
    );
  });
  tearDown(() => bridge.dispose());

  test(
    'refuses identity, method and action overrides before any model call',
    () async {
      bridge.receive('invalid');
      request(1, 'agent.startTask', action);
      request(2, 'hello');
      request(3, 'run.create');
      request(4, 'agent.startTask', {...action, 'privacy_mode': 'allow_cloud'});
      request(5, 'agent.startTask', {...action, 'action_id': 'shell.run'});
      await flush();
      expect(messages.map((e) => e['error']?['code']), [
        'NOT_READY',
        null,
        'ACTION_UNSUPPORTED',
        'INVALID_INPUT',
        'CAPABILITY_DENIED',
      ]);
      expect(repo.started, isEmpty);
    },
  );

  test(
    'orders the ACK before fast deltas and filters duplicate, foreign and stale messages',
    () async {
      request(1, 'hello');
      request(2, 'agent.startTask', action);
      request(2, 'agent.startTask', action);
      final task = repo.started.single;
      repo.emit('other', 1);
      repo.emit(task, 1);
      repo.emit(task, 1);
      repo.emit(task, 2, 'agent.completed');
      repo.emit(task, 3);
      await flush();
      expect(messages[1]['result']['taskId'], task);
      expect(messages.skip(2).map((e) => e['type']), [
        'agent.delta',
        'agent.completed',
      ]);
      expect(messages[2]['text'], '你好');
      expect(messages[2].containsKey('private'), isFalse);
    },
  );

  test('only owns its current task and aborts it on teardown', () async {
    request(1, 'hello');
    request(2, 'agent.startTask', action);
    await flush();
    request(3, 'agent.cancel', {'task_id': 'other'});
    request(4, 'agent.startTask', action);
    await flush();
    expect(repo.cancelled, isEmpty);
    expect(messages.last['error']['code'], 'BUSY');
    bridge.dispose();
    expect(repo.cancelled, [repo.started.single]);
    expect(repo.events.hasListener, isFalse);
  });

  test(
    'stream gaps and disconnects end the task without applying stale deltas',
    () async {
      request(1, 'hello');
      request(2, 'agent.startTask', action);
      await flush();
      repo.emit(repo.started.single, 2);
      await flush();
      expect(messages.last['code'], 'STREAM_INTERRUPTED');
      request(3, 'agent.startTask', action);
      await flush();
      repo.states.add(false);
      repo.emit(repo.started.last, 1);
      await flush();
      expect(messages.last['code'], 'HOST_DISCONNECTED');
    },
  );

  testWidgets(
    'desktop rail opens translation independently of chat and skills',
    (tester) async {
      var opened = false;
      await tester.pumpWidget(
        ShadApp(
          home: Scaffold(
            body: LeftNavigationRail(
              isHomeActive: true,
              isSkillsActive: false,
              isSettingsActive: false,
              onHomeTap: () {},
              onSkillsTap: () {},
              onSettingsTap: () {},
              onTranslationTap: () => opened = true,
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('翻译'));
      await tester.pump();
      expect(opened, isTrue);
    },
  );
}
