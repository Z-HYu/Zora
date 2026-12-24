import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/settings/settings_repository.dart';
import 'package:zora_flutter/features/settings/settings_view_model.dart';

import '../../support/fake_agent_transport.dart';

void main() {
  group('SettingsViewModel Test', () {
    late SettingsRepository repository;
    late SettingsViewModel viewModel;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      AgentClient.autoReconnect = false;
      repository = SettingsRepository();
      viewModel = SettingsViewModel(repository: repository);
    });

    tearDown(() {
      viewModel.dispose();
      AgentClient().debugReset();
      AgentClient.autoReconnect = true;
    });

    test('validates the current schema and clears stale model values', () {
      viewModel.invalidateProbe(
        editing: {
          'parameter_schema': {
            'properties': {
              'count': {
                'type': 'integer',
                'minimum': 1,
                'maximum': 4,
                'default': 1,
              },
              'size': {
                'type': 'string',
                'pattern': r'^\d+x\d+$',
                'default': '1024x1024',
              },
            },
          },
          'parameters': {'count': 2, 'unused': 'old'},
        },
      );
      expect(viewModel.parameters.values, {'count': 2, 'size': '1024x1024'});
      viewModel.setModelParameter('count', 5);
      expect(viewModel.parameters.isValid, isFalse);
      viewModel.setModelParameter('count', 3);
      viewModel.setModelParameter('size', 'bad size');
      expect(viewModel.parameters.isValid, isFalse);
      viewModel.setModelParameter('size', '1024x1536');
      expect(viewModel.parameters.isValid, isTrue);
      viewModel.invalidateProbe();
      expect(viewModel.parameters.values, isEmpty);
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

    test('security tab stores kill switch from events', () async {
      viewModel.changeTab('security');
      expect(viewModel.activeTab, equals('security'));
      AgentClient().eventController.add(
        ZoraEvent(
          eventId: 'evt_sec_1',
          type: 'security.status_response',
          seq: 1,
          createdAt: DateTime.now().millisecondsSinceEpoch,
          source: 'system',
          scope: 'local',
          payload: {
            'kill': {'engaged': true},
            'policy': {
              'allowlist': null,
              'denylist': ['shell.run'],
            },
          },
        ),
      );
      await Future.delayed(const Duration(milliseconds: 10));
      expect(viewModel.killEngaged, isTrue);
      expect(viewModel.denylist, ['shell.run']);
    });

    test(
      'ViewModel listens to repository modelsStream and updates state',
      () async {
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
                'purpose': 'chat',
                'isActive': 0,
                'type': 'openai-compatible',
              },
              {
                'id': 'model_img',
                'name': 'OpenAI Image',
                'endpoint': 'https://api.openai.com/v1',
                'modelId': 'gpt-image-1',
                'purpose': 'image_generation',
                'isActive': 1,
                'type': 'openai-compatible',
              },
            ],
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
        expect(viewModel.models, hasLength(2));
        expect(
          viewModel.chatModels.map((m) => m['id']),
          equals(['model_openai']),
        );
        expect(
          viewModel.imageModels.map((m) => m['id']),
          equals(['model_img']),
        );
        expect(notified, isTrue);
      },
    );

    test('applying an endpoint connects only the injected transport', () async {
      final fake = FakeAgentTransport()..deferHandshake = true;
      addTearDown(fake.dispose);
      final settings = SettingsRepository(transport: fake);
      final vm = SettingsViewModel(repository: settings);
      addTearDown(vm.dispose);
      final url = await vm.applyAgentUrl('10.0.2.2:9000');
      expect(url, 'ws://10.0.2.2:9000');
      expect(await settings.loadAgentUrl(), url);
      expect(fake.serverUrl, url);
      expect(fake.connectCalls, 1);
      expect(fake.isConnected, isFalse);
      expect(AgentClient().serverUrl, AgentEndpoint.defaultUrl());
    });
  });
}
