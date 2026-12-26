import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/agent_client/agent_transport.dart';
import 'package:zora_flutter/features/skills/skills_repository.dart';

import '../../support/fake_agent_transport.dart';

void main() {
  late FakeAgentTransport transport;
  late RuntimeSkillsRepository repository;

  setUp(() {
    transport = FakeAgentTransport()..connect();
    repository = RuntimeSkillsRepository(
      transport,
      transport.events,
      transport.connectionStatus,
    );
  });

  tearDown(() {
    repository.dispose();
    transport.dispose();
  });

  void reply(String type, String id, {bool replay = false}) {
    transport.emit(
      ZoraEvent(
        eventId: type,
        type: type,
        seq: 0,
        createdAt: 1,
        source: 'system',
        scope: 'local',
        isReplay: replay,
        payload: {'command_id': id, 'message': '版本冲突'},
      ),
    );
  }

  test(
    'concurrent requests correlate by command and expected response',
    () async {
      final listing = repository.request('skill.list');
      final detail = repository.request('skill.detail');
      final listId = transport.commandIds['skill.list']!;
      final detailId = transport.commandIds['skill.detail']!;
      reply('skill.error', detailId, replay: true);
      reply('skill.response', listId);
      reply('skill.response', detailId);
      reply('skill.list_response', listId);
      expect((await listing)['command_id'], listId);
      expect((await detail)['command_id'], detailId);
      expect(transport.eventListens, 1);
    },
  );

  test('errors and disconnect retire only outstanding commands', () async {
    final toggle = repository.request('skill.toggle');
    final detail = repository.request('skill.detail');
    reply('skill.error', transport.commandIds['skill.toggle']!);
    await expectLater(
      toggle,
      throwsA(
        isA<StateError>().having((error) => error.message, 'message', '版本冲突'),
      ),
    );
    transport.transition(ConnectionPhase.disconnected);
    await expectLater(detail, throwsStateError);
    await expectLater(repository.request('skill.list'), throwsStateError);
    expect(transport.commands, ['skill.toggle', 'skill.detail']);
  });
}
