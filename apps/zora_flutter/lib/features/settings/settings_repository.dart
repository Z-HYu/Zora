import 'dart:async';
import '../../agent_client/agent_client.dart';

class SettingsRepository {
  Stream<List<dynamic>> get modelsStream => AgentClient()
      .events
      .where((event) => event.type == 'model.list_response')
      .map((event) => event.payload['models'] as List<dynamic>);

  void fetchModels() {
    AgentClient().fetchModels();
  }

  void addModel({
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
  }) {
    AgentClient().addModel(name, endpoint, apiKey, modelId);
  }

  void activateModel(String id) {
    AgentClient().activateModel(id);
  }

  void deleteModel(String id) {
    AgentClient().deleteModel(id);
  }
}
