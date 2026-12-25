import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/features/settings/settings_providers.dart';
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

    test('routes model test, save, kill switch, and audit export through the overridden transport', () async {
      final prefs = await SharedPreferences.getInstance();
      final primary = FakeAgentTransport();
      final other = FakeAgentTransport();
      addTearDown(primary.dispose);
      addTearDown(other.dispose);

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          agentTransportProvider.overrideWithValue(primary),
        ],
      );
      addTearDown(container.dispose);

      final vm = SettingsViewModel(
        repository: container.read(settingsRepositoryProvider),
      );
      addTearDown(vm.dispose);

      vm.testModel(
        name: 'Primary',
        endpoint: 'https://primary.example/v1',
        apiKey: 'sk-only-primary',
        modelId: 'gpt-primary',
      );
      expect(vm.isTesting, isTrue);
      expect(primary.lastModelTest?['apiKey'], 'sk-only-primary');
      expect(other.commands, isEmpty);

      other.emit(
        ZoraEvent(
          eventId: 'other-probe',
          type: 'model.test_response',
          seq: 0,
          createdAt: 1,
          source: 'system',
          scope: 'local',
          payload: const {'ok': true, 'probe_id': 'wrong_probe'},
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(vm.isTesting, isTrue);
      expect(vm.probeId, isNull);

      primary.emit(
        ZoraEvent(
          eventId: 'primary-probe',
          type: 'model.test_response',
          seq: 0,
          createdAt: 2,
          source: 'system',
          scope: 'local',
          payload: const {
            'ok': true,
            'probe_id': 'probe_1',
            'latency_ms': 25,
            'capability': {'chat': true},
          },
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(vm.isTesting, isFalse);
      expect(vm.testPassed, isTrue);
      expect(vm.probeId, 'probe_1');

      vm.addModel(
        name: 'Primary',
        endpoint: 'https://primary.example/v1',
        apiKey: 'sk-only-primary',
        modelId: 'gpt-primary',
      );
      expect(primary.lastModelAdd?['probeId'], 'probe_1');
      expect(primary.lastModelAdd?['apiKey'], 'sk-only-primary');

      vm.setKillSwitch(true);
      expect(vm.securityLoading, isTrue);
      primary.emit(
        ZoraEvent(
          eventId: 'primary-kill',
          type: 'security.kill_changed',
          seq: 0,
          createdAt: 3,
          source: 'system',
          scope: 'local',
          payload: const {
            'kill': {'engaged': true},
          },
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(vm.securityLoading, isFalse);
      expect(vm.killEngaged, isTrue);

      vm.requestAuditExport();
      expect(vm.exporting, isTrue);
      primary.emit(
        ZoraEvent(
          eventId: 'primary-audit',
          type: 'audit.export_response',
          seq: 0,
          createdAt: 4,
          source: 'system',
          scope: 'local',
          payload: const {'events': []},
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(vm.exporting, isFalse);
      expect(vm.lastAuditExport, isNotNull);

      expect(other.commands, isEmpty);
    });
  });
}
