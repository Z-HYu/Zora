import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/skills/skills_repository.dart';
import 'package:zora_flutter/features/skills/skills_view_model.dart';

void main() {
  group('SkillsViewModel Test', () {
    late SkillsRepository repository;
    late SkillsViewModel viewModel;

    setUp(() {
      repository = SkillsRepository();
      viewModel = SkillsViewModel(repository: repository);
    });

    tearDown(() {
      viewModel.dispose();
    });

    test('Initial states', () {
      expect(viewModel.isLoading, isTrue);
      expect(viewModel.skills, isEmpty);
      expect(viewModel.selectedSkillId, isNull);
    });

    test('selectSkill updates selection and notifies listeners', () {
      bool notified = false;
      viewModel.addListener(() {
        notified = true;
      });

      viewModel.selectSkill('skill_a');
      expect(viewModel.selectedSkillId, equals('skill_a'));
      expect(notified, isTrue);
    });

    test('ViewModel listens to repository skillsStream, updates list, and selects first skill', () async {
      final mockEvent = ZoraEvent(
        eventId: 'evt_skill_2',
        type: 'skill.list_response',
        seq: 2,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        source: 'agent',
        scope: 'skills',
        payload: {
          'skills': [
            {
              'id': 'skill_browser',
              'name': 'Web Browser tool',
              'version': '2.0.0',
              'enabled': false,
            },
            {
              'id': 'skill_terminal',
              'name': 'Local Terminal tool',
              'version': '1.0.0',
              'enabled': true,
            }
          ]
        },
      );

      bool notified = false;
      viewModel.addListener(() {
        notified = true;
      });

      AgentClient().eventController.add(mockEvent);

      await Future.delayed(const Duration(milliseconds: 10));

      expect(viewModel.isLoading, isFalse);
      expect(viewModel.skills, hasLength(2));
      // First skill should be auto selected
      expect(viewModel.selectedSkillId, equals('skill_browser'));
      expect(notified, isTrue);
    });

    test('toggleSkill updates state optimistically', () async {
      final mockEvent = ZoraEvent(
        eventId: 'evt_skill_3',
        type: 'skill.list_response',
        seq: 3,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        source: 'agent',
        scope: 'skills',
        payload: {
          'skills': [
            {
              'id': 'skill_toggle_test',
              'name': 'Toggle Test',
              'version': '1.0.0',
              'enabled': false,
            }
          ]
        },
      );

      AgentClient().eventController.add(mockEvent);
      await Future.delayed(const Duration(milliseconds: 10));

      expect(viewModel.skills.first['enabled'], isFalse);

      bool notified = false;
      viewModel.addListener(() {
        notified = true;
      });

      // Optimistically toggle to true
      viewModel.toggleSkill('skill_toggle_test', true);

      expect(viewModel.skills.first['enabled'], isTrue);
      expect(notified, isTrue);
    });
  });
}
