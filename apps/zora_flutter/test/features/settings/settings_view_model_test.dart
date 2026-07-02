import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/settings/settings_repository.dart';
import 'package:zora_flutter/features/settings/settings_view_model.dart';

void main() {
  group('SettingsViewModel Test', () {
    late SettingsRepository repository;
    late SettingsViewModel viewModel;

    setUp(() {
      repository = SettingsRepository();
      viewModel = SettingsViewModel(repository: repository);
    });

    tearDown(() {
      viewModel.dispose();
    });

    test('Initial states', () {
      expect(viewModel.activeTab, equals('general'));
      expect(viewModel.isLoadingModels, isTrue);
      expect(viewModel.models, isEmpty);
    });

    test('changeTab updates activeTab and notifies listeners', () {
      bool notified = false;
      viewModel.addListener(() {
        notified = true;
      });

      viewModel.changeTab('models');
      expect(viewModel.activeTab, equals('models'));
      expect(notified, isTrue);
    });

    test('ViewModel listens to repository modelsStream and updates state', () async {
      final mockEvent = ZoraEvent(
        eventId: 'evt_model_2',
        type: 'model.list_response',
        seq: 2,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        source: 'agent',
        scope: 'settings',
        payload: {
          'models': [
            {
              'id': 'model_openai',
              'name': 'OpenAI GPT-4',
              'endpoint': 'https://api.openai.com/v1',
              'modelId': 'gpt-4o',
              'isActive': 0,
              'type': 'cloud',
            }
          ]
        },
      );

      bool notified = false;
      viewModel.addListener(() {
        notified = true;
      });

      // Emulate events roundtrip
      AgentClient().eventController.add(mockEvent);

      // Give event dispatcher a moment to propagate
      await Future.delayed(const Duration(milliseconds: 10));

      expect(viewModel.isLoadingModels, isFalse);
      expect(viewModel.models, isNotEmpty);
      expect(viewModel.models.first['id'], equals('model_openai'));
      expect(notified, isTrue);
    });
  });
}
