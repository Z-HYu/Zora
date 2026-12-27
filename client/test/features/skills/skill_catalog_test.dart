import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/agent_client/agent_transport.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/app/language_provider.dart';
import 'package:zora_flutter/features/runs/run_providers.dart';
import 'package:zora_flutter/features/skills/skill_catalog.dart';

import '../../support/fake_agent_transport.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeAgentTransport transport;
  late ProviderContainer container;

  setUp(() {
    transport = FakeAgentTransport()..connect();
    container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [agentTransportProvider.overrideWithValue(transport)],
    );
  });
  tearDown(() {
    container.dispose();
    transport.dispose();
  });

  void emit(String type, Map<String, dynamic> payload) {
    transport.emit(
      ZoraEvent(
        eventId: type,
        type: type,
        seq: 0,
        createdAt: 1,
        source: 'system',
        scope: 'local',
        payload: payload,
      ),
    );
  }

  Future<void> respond(String id, {String? commandId}) async {
    emit('skill.list_response', {
      'command_id': commandId ?? transport.commandIds['skill.list'],
      'skills': [
        {'id': id, 'enabled': true, 'revision': 1},
      ],
    });
    await Future<void>.delayed(Duration.zero);
  }

  test(
    'concurrent reads and send validation share one catalogue request',
    () async {
      final catalog = container.read(skillCatalogProvider.notifier);
      final check = catalog.available('notes');
      final other = catalog.available('other');
      expect(transport.commands, ['skill.list']);
      await respond('notes');
      expect(await check, isTrue);
      expect(await other, isFalse);
      expect(container.read(skillCatalogProvider).skills.single.id, 'notes');
      expect(transport.eventListens, 1);
      expect(transport.connectionListens, 1);
      container.dispose();
      expect(transport.eventCancels, 1);
      expect(transport.connectionCancels, 1);
    },
  );

  test(
    'a change during a read triggers one follow-up and rejects stale lists',
    () async {
      final catalog = container.read(skillCatalogProvider.notifier);
      final oldId = transport.commandIds['skill.list']!;
      emit('skill.changed', {});
      emit('skill.changed', {});
      final check = catalog.available('new');
      expect(transport.commands, ['skill.list']);
      await respond('old');
      expect(transport.commands, ['skill.list', 'skill.list']);
      await respond('new');
      expect(await check, isTrue);
      await respond('stale', commandId: oldId);
      expect(container.read(skillCatalogProvider).skills.single.id, 'new');
    },
  );

  test('identity changes clear cached rows and retire old requests', () async {
    final catalog = container.read(skillCatalogProvider.notifier);
    await respond('old');
    final check = catalog.available('old');
    final previous = transport.commandIds['skill.list']!;
    transport.changeRunScope();
    expect(container.read(skillCatalogProvider).skills, isEmpty);
    await respond('old', commandId: previous);
    await respond('current');
    expect(await check, isFalse);
    expect(container.read(skillCatalogProvider).skills.single.id, 'current');
  });

  test(
    'Runs and Skills share the same subscription across reconnect',
    () async {
      container.read(runProjectionProvider.notifier).start();
      expect(container.read(skillCatalogProvider).isLoading, isTrue);
      await respond('before');
      transport.transition(ConnectionPhase.disconnected);
      expect(container.read(skillCatalogProvider).error, isNotNull);
      transport.connect();
      await respond('after');
      final catalog = container.read(skillCatalogProvider);
      expect(catalog.error, isNull);
      expect(catalog.isLoading, isFalse);
      expect(catalog.skills.single.id, 'after');
      expect(
        transport.commands.where((type) => type == 'skill.list'),
        hasLength(2),
      );
      expect(transport.eventListens, 1);
      expect(transport.connectionListens, 1);
    },
  );

  test('a write broadcast and its reply cause a single list refresh', () async {
    final catalog = container.read(skillCatalogProvider.notifier);
    await respond('notes');
    final command = catalog.toggleSkill('notes', false);
    expect(container.read(skillCatalogProvider).skills.single.enabled, isFalse);
    emit('skill.changed', {});
    emit('skill.response', {
      'command_id': transport.commandIds['skill.toggle'],
    });
    await command;
    await respond('changed');
    expect(transport.commands, ['skill.list', 'skill.toggle', 'skill.list']);
    expect(container.read(skillCatalogProvider).skills.single.id, 'changed');
  });

  test(
    'locale updates preserve pending writes and translate offline state',
    () async {
      final listener = container.listen(skillCatalogProvider, (_, _) {});
      final catalog = container.read(skillCatalogProvider.notifier);
      final languages = container.read(languageSettingsProvider.notifier);
      await respond('notes');
      final command = catalog.toggleSkill('notes', false);
      await languages.select(AppLanguage.en);
      await container.pump();
      expect(container.read(skillCatalogProvider).busy, isTrue);
      expect(transport.commands, ['skill.list', 'skill.toggle']);
      emit('skill.response', {
        'command_id': transport.commandIds['skill.toggle'],
      });
      await command;
      expect(transport.commands, ['skill.list', 'skill.toggle', 'skill.list']);
      await respond('notes');
      listener.close();
      await container.pump();
      await languages.select(AppLanguage.zh);
      container.listen(skillCatalogProvider, (_, _) {});
      await container.pump();
      expect(transport.commands.where((c) => c == 'skill.list'), hasLength(3));
      await respond('notes');
      transport.transition(ConnectionPhase.disconnected);
      expect(container.read(skillCatalogProvider).error, '连接已断开');
      await languages.select(AppLanguage.en);
      await container.pump();
      expect(container.read(skillCatalogProvider).error, 'Disconnected');
      expect(transport.commands.where((c) => c == 'skill.list'), hasLength(3));
    },
  );

  test(
    'a read-only catalogue keeps summaries immutable and rejects writes',
    () async {
      final catalog = container.read(skillCatalogProvider.notifier);
      final tags = ['local'];
      emit('skill.list_response', {
        'command_id': transport.commandIds['skill.list'],
        'can_manage': false,
        'skills': [
          {'id': 'notes', 'enabled': true, 'tags': tags},
        ],
      });
      await Future<void>.delayed(Duration.zero);
      final state = container.read(skillCatalogProvider);
      tags.clear();
      expect(state.canManage, isFalse);
      expect(state.skills.single['tags'], ['local']);
      expect(state.skills.clear, throwsUnsupportedError);
      expect(
        (state.skills.single['tags'] as List).clear,
        throwsUnsupportedError,
      );
      await catalog.toggleSkill('notes', false);
      expect(transport.commands, ['skill.list']);
      expect(state.skills.single.enabled, isTrue);
    },
  );
}
