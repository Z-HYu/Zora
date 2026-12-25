import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/runs/run_repository.dart';

import '../../support/fake_agent_transport.dart';

void main() {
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
        'input': input,
        'modelId': 'model-a',
        'skillSelection': skill,
        'privacyMode': 'local_only',
      });
      repository.resolveApproval('a', 'deny');
      expect(transport.commands, ['create:task', 'approval:a:deny']);
    },
  );

  test(
    'workspace cleanup events reach the repository without a run id',
    () async {
      final client = AgentClient();
      final repository = RunRepository(client: client);
      final next = repository.events.first;
      client.eventController.add(
        ZoraEvent.fromJson({
          'event_id': 'removed',
          'type': 'run.history_removed',
          'seq': 0,
          'created_at': 0,
          'scope': 'local',
          'source': 'system',
          'payload': {
            'ids': ['old', 'older'],
          },
        }),
      );
      final event = await next;
      expect(event.runId, isNull);
      expect(event.type, 'run.history_removed');
      expect(event.payload['ids'], ['old', 'older']);
    },
  );
}
