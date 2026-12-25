import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/settings/settings_repository.dart';

import '../../support/fake_agent_transport.dart';

void main() {
  group('SettingsRepository Test', () {
    late SettingsRepository repository;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      repository = SettingsRepository();
    });

    test('modelsStream filters and maps model.list_response events', () async {
      final mockEvent = ZoraEvent(
        eventId: 'evt_model_1',
        type: 'model.list_response',
        seq: 1,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        source: 'agent',
        scope: 'settings',
        payload: {
          'models': [
            {
              'id': 'model_deepseek',
              'name': 'DeepSeek Chat',
              'endpoint': 'https://api.deepseek.com/v1',
              'modelId': 'deepseek-chat',
              'isActive': 1,
              'type': 'cloud',
            },
          ],
        },
      );

      // We expect the modelsStream to yield the models list
      expect(
        repository.modelsStream,
        emits(
          contains(
            predicate((model) => (model as Map)['id'] == 'model_deepseek'),
          ),
        ),
      );

      // Push the event into AgentClient event controller
      AgentClient().eventController.add(mockEvent);
    });

    test('model probe forwards parameter choices and observed behavior', () async {
      final event = repository.modelTestStream.first;
      AgentClient().eventController.add(
        ZoraEvent(
          eventId: 'probe',
          type: 'model.test_response',
          seq: 1,
          createdAt: 1,
          source: 'agent',
          scope: 'settings',
          payload: const {
            'checks': {
              'disable_thinking': {'detail': 'reasoning_still_observed'},
            },
            'capability': {
              'parameter_schema': {
                'properties': {
                  'thinking': {
                    'enum': ['auto', 'on', 'off'],
                  },
                },
              },
            },
          },
        ),
      );
      final payload = (await event).payload;
      expect(
        payload['capability']['parameter_schema']['properties']['thinking']['enum'],
        contains('off'),
      );
      expect(
        payload['checks']['disable_thinking']['detail'],
        'reasoning_still_observed',
      );
    });

    test('loadAgentUrl returns platform default when unset', () async {
      expect(await repository.loadAgentUrl(), AgentEndpoint.defaultUrl());
    });

    test('saveAgentUrl persists a normalized websocket url', () async {
      final saved = await repository.saveAgentUrl('10.0.2.2');
      expect(saved, 'ws://10.0.2.2:8080');
      expect(await repository.loadAgentUrl(), 'ws://10.0.2.2:8080');
    });

    test('routes settings commands and response streams only to the injected transport', () async {
      final primary = FakeAgentTransport();
      final other = FakeAgentTransport();
      addTearDown(primary.dispose);
      addTearDown(other.dispose);

      final injected = SettingsRepository(transport: primary);
      final capability = <String, dynamic>{'supports_thinking': true};

      injected.testModel(
        name: 'Primary Model',
        endpoint: 'https://primary.example/v1',
        apiKey: 'sk-test-primary',
        modelId: 'gpt-test',
        provider: 'openai-compatible',
        purpose: 'chat',
        generateSample: true,
        existingId: 'existing-1',
      );
      injected.addModel(
        name: 'Primary Model',
        endpoint: 'https://primary.example/v1',
        apiKey: 'sk-test-primary',
        modelId: 'gpt-test',
        probeId: 'probe-1',
        provider: 'openai-compatible',
        purpose: 'chat',
        capability: capability,
      );
      injected.updateModel(
        id: 'model-1',
        name: 'Primary Model Updated',
        endpoint: 'https://primary.example/v1',
        apiKey: 'sk-test-updated',
        modelId: 'gpt-test-v2',
        probeId: 'probe-2',
        provider: 'openai-compatible',
        purpose: 'image_generation',
        capability: capability,
      );
      injected.activateModel('model-1');
      injected.deleteModel('model-2');
      injected.setKillSwitch(true);
      injected.exportAudit();

      expect(primary.commands, [
        'model.test:gpt-test',
        'model.add:gpt-test',
        'model.update:model-1',
        'model.activate:model-1',
        'model.delete:model-2',
        'kill:true',
        'audit',
      ]);
      expect(primary.lastModelTest, {
        'name': 'Primary Model',
        'endpoint': 'https://primary.example/v1',
        'apiKey': 'sk-test-primary',
        'modelId': 'gpt-test',
        'provider': 'openai-compatible',
        'purpose': 'chat',
        'generateSample': true,
        'existingId': 'existing-1',
      });
      expect(primary.lastModelAdd, {
        'name': 'Primary Model',
        'endpoint': 'https://primary.example/v1',
        'apiKey': 'sk-test-primary',
        'modelId': 'gpt-test',
        'probeId': 'probe-1',
        'provider': 'openai-compatible',
        'purpose': 'chat',
        'capability': capability,
      });
      expect(primary.lastModelUpdate, {
        'id': 'model-1',
        'name': 'Primary Model Updated',
        'endpoint': 'https://primary.example/v1',
        'apiKey': 'sk-test-updated',
        'modelId': 'gpt-test-v2',
        'probeId': 'probe-2',
        'provider': 'openai-compatible',
        'purpose': 'image_generation',
        'capability': capability,
      });
      expect(primary.lastKillSwitch, {'engaged': true, 'reason': null});
      expect(primary.lastAuditExport, {
        'since': null,
        'until': null,
        'limit': null,
      });
      expect(other.commands, isEmpty);

      final received = <String>[];
      final sub = injected.modelTestStream.listen(
        (event) => received.add(event.eventId),
      );
      addTearDown(sub.cancel);

      other.emit(
        ZoraEvent(
          eventId: 'from-other',
          type: 'model.test_response',
          seq: 0,
          createdAt: 1,
          source: 'system',
          scope: 'local',
          payload: const {'ok': true},
        ),
      );
      primary.emit(
        ZoraEvent(
          eventId: 'from-primary',
          type: 'model.test_response',
          seq: 0,
          createdAt: 2,
          source: 'system',
          scope: 'local',
          payload: const {'ok': true},
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(received, ['from-primary']);
    });
  });
}
