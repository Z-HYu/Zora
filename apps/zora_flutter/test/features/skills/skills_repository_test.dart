import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/skills/skills_repository.dart';

void main() {
  group('SkillsRepository Test', () {
    late SkillsRepository repository;

    setUp(() {
      repository = SkillsRepository();
    });

    test('skillsStream filters and maps skill.list_response events', () async {
      final mockEvent = ZoraEvent(
        eventId: 'evt_skill_1',
        type: 'skill.list_response',
        seq: 1,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        source: 'agent',
        scope: 'skills',
        payload: {
          'skills': [
            {
              'id': 'skill_filesystem',
              'name': 'Filesystem Access',
              'version': '1.0.0',
              'enabled': true,
            }
          ]
        },
      );

      expect(
        repository.skillsStream,
        emits(
          contains(
            predicate((skill) => (skill as Map)['id'] == 'skill_filesystem'),
          ),
        ),
      );

      AgentClient().eventController.add(mockEvent);
    });
  });
}
