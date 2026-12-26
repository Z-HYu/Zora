import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/runs/run_repository.dart';

import '../../support/fake_agent_transport.dart';

void main() {
  test('history requests preserve the caller ID within a transport scope', () {
    final transport = FakeAgentTransport()..connect();
    addTearDown(transport.dispose);
    final repository = RunRepository(client: transport);
    final scope = repository.runScope;
    repository.fetchThreadMessages('t', beforeId: 'm', commandId: 'page');
    expect(transport.commands, ['messages:t:m']);
    expect(transport.messageCommandIds['t'], 'page');
    transport.connect();
    expect(repository.runScope, scope);
    transport.changeRunScope();
    expect(repository.runScope, isNot(scope));
    final changed = repository.runScope;
    transport.connect(url: 'ws://other');
    expect(repository.runScope, isNot(changed));
    transport.connect(url: 'ws://fake');
    expect(repository.runScope, isNot(changed));
  });

  test(
    'mutations preserve IDs and return the transport dispatch outcome',
    () async {
      final transport = FakeAgentTransport()..dispatchResult = false;
      addTearDown(transport.dispose);
      final repository = RunRepository(client: transport);
      repository.fetchPendingApprovals(commandId: 'list');
      final results = await Future.wait([
        repository.createThread('t', commandId: 'new'),
        repository.renameThread('t', 'topic', commandId: 'rename'),
        repository.deleteThread('t', commandId: 'delete'),
        repository.createRun(
          'prompt',
          threadId: 't',
          runId: 'r',
          commandId: 'start',
        ),
        repository.cancelRun('r', commandId: 'cancel'),
        repository.pauseRun('r', commandId: 'pause'),
        repository.resumeRun('r', commandId: 'resume'),
        repository.setRunModel('r', 'm', commandId: 'change'),
        repository.resolveApproval(
          'a',
          'denied',
          runId: 'r',
          toolCallId: 'tool',
          commandId: 'deny',
        ),
      ]);
      expect(results, everyElement(isFalse));
      expect(transport.commandIds, {
        'approval.list': 'list',
        'thread.create': 'new',
        'thread.rename': 'rename',
        'thread.delete': 'delete',
        'run.create': 'start',
        'run.cancel': 'cancel',
        'run.pause': 'pause',
        'run.resume': 'resume',
        'run.model.set': 'change',
        'approval.resolve': 'deny',
      });
      expect(transport.commands, hasLength(10));
    },
  );

  test('run events carry the same thread position through replay and serialization', () async {
    final transport = FakeAgentTransport();
    addTearDown(transport.dispose);
    final repository = RunRepository(client: transport);
    final metadata = {
      'eventId': 'e',
      'seq': 1,
      'runSeq': 4,
      'source': 'system',
      'scope': 'local',
      'isReplay': true,
    };
    final wire = {
      'type': 'RUN_STARTED',
      'threadId': 't',
      'runId': 'r',
      'timestamp': 10,
      'metadata': metadata,
    };
    final next = repository.events.first;
    transport.emit(ZoraEvent.fromJson(wire));
    final event = await next;
    expect(event.runSeq, 4);
    expect(event.seq, 1);
    expect(event.toJson()['run_seq'], 4);
    for (final invalid in [null, 0, -1]) {
      expect(
        () => ZoraEvent.fromJson({
          ...wire,
          'metadata': {...metadata, 'runSeq': invalid},
        }),
        throwsFormatException,
      );
    }
  });

  test(
    'repository forwards explicit transport command and privacy options',
    () async {
      final transport = FakeAgentTransport();
      addTearDown(transport.dispose);
      final repository = RunRepository(client: transport);
      final input = <Map<String, dynamic>>[
        {'type': 'text', 'text': 'task'},
      ];
      final skill = <String, dynamic>{'id': 'skill-a'};
      expect(
        await repository.createRun(
          'task',
          runId: 'r',
          threadId: 't',
          input: input,
          modelId: 'model-a',
          skillSelection: skill,
          privacyMode: 'local_only',
        ),
        isTrue,
      );
      expect(transport.lastCreate, {
        'prompt': 'task',
        'runId': 'r',
        'threadId': 't',
        'input': input,
        'modelId': 'model-a',
        'skillSelection': skill,
        'privacyMode': 'local_only',
      });
      repository.resolveApproval('a', 'denied', runId: 'r', toolCallId: 'c');
      expect(transport.commands, ['create:task', 'approval:r:c:a:denied']);
    },
  );

  test(
    'workspace cleanup events reach the repository without a run id',
    () async {
      final client = AgentClient();
      addTearDown(client.dispose);
      final repository = RunRepository(client: client);
      final next = repository.events.first;
      client.eventController.add(
        ZoraEvent.fromJson({
          'type': 'CUSTOM',
          'name': 'thread.history_removed',
          'timestamp': 0,
          'metadata': {
            'eventId': 'removed',
            'seq': 0,
            'scope': 'local',
            'source': 'system',
          },
          'value': {
            'thread_ids': ['old', 'older'],
          },
        }),
      );
      final event = await next;
      expect(event.runId, isNull);
      expect(event.type, 'thread.history_removed');
      expect(event.payload['thread_ids'], ['old', 'older']);
    },
  );
}
