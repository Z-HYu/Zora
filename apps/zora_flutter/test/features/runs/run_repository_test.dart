import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/runs/run_repository.dart';

void main() {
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
