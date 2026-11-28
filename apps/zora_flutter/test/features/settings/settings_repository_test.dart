import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/settings/settings_repository.dart';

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

    test('loadAgentUrl returns platform default when unset', () async {
      expect(await repository.loadAgentUrl(), AgentEndpoint.defaultUrl());
    });

    test('saveAgentUrl persists a normalized websocket url', () async {
      final saved = await repository.saveAgentUrl('10.0.2.2');
      expect(saved, 'ws://10.0.2.2:8080');
      expect(await repository.loadAgentUrl(), 'ws://10.0.2.2:8080');
    });
  });
}
