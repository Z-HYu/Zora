/// Settings 数据访问：模型 endpoint 的 list/test/add/activate/delete。
library;

import 'dart:async';
import '../../agent_client/agent_client.dart';
import '../../agent_client/models.dart';

class SettingsRepository {
  Stream<List<dynamic>> get modelsStream => AgentClient()
      .events
      .where((event) => event.type == 'model.list_response')
      .map((event) => event.payload['models'] as List<dynamic>);

  Stream<ZoraEvent> get modelTestStream => AgentClient()
      .events
      .where((event) => event.type == 'model.test_response');

  Stream<ZoraEvent> get modelAddErrorStream => AgentClient()
      .events
      .where((event) => event.type == 'model.add_response');

  void fetchModels() {
    AgentClient().fetchModels();
  }

  void testModel({
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
    String? provider,
    String? existingId,
  }) {
    AgentClient().testModel(
      name: name,
      endpoint: endpoint,
      apiKey: apiKey,
      modelId: modelId,
      provider: provider,
      existingId: existingId,
    );
  }

  void addModel({
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
    required String probeId,
    String? provider,
    Map<String, dynamic>? capability,
  }) {
    AgentClient().addModel(
      name: name,
      endpoint: endpoint,
      apiKey: apiKey,
      modelId: modelId,
      probeId: probeId,
      provider: provider,
      capability: capability,
    );
  }

  void updateModel({
    required String id,
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
    required String probeId,
    String? provider,
    Map<String, dynamic>? capability,
  }) {
    AgentClient().updateModel(
      id: id,
      name: name,
      endpoint: endpoint,
      apiKey: apiKey,
      modelId: modelId,
      probeId: probeId,
      provider: provider,
      capability: capability,
    );
  }

  void activateModel(String id) {
    AgentClient().activateModel(id);
  }

  void deleteModel(String id) {
    AgentClient().deleteModel(id);
  }
}
