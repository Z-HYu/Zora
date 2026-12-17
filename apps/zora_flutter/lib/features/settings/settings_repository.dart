/// Settings 数据访问：本机 Agent URL + 模型 endpoint CRUD。
library;

import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import '../../agent_client/agent_client.dart';

class SettingsRepository {
  Future<String> loadAgentUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(AgentEndpoint.prefsKey);
    if (stored == null || stored.trim().isEmpty) {
      return AgentEndpoint.defaultUrl();
    }
    return AgentEndpoint.normalize(stored);
  }

  Future<String> saveAgentUrl(String url) async {
    final normalized = AgentEndpoint.normalize(url);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(AgentEndpoint.prefsKey, normalized);
    return normalized;
  }

  void reconnectAgent(String url) {
    AgentClient().connect(url: url);
  }

  Stream<ZoraEvent> get securityStatusStream => AgentClient().events.where(
    (event) =>
        event.type == 'security.status_response' ||
        event.type == 'security.kill_changed' ||
        event.type == 'security.policy_response',
  );

  Stream<ZoraEvent> get auditExportStream => AgentClient().events.where(
    (event) => event.type == 'audit.export_response',
  );

  Stream<ZoraEvent> get securityErrorStream => AgentClient().events.where(
    (event) => event.type == 'security.error',
  );

  void fetchSecurityStatus() {
    AgentClient().fetchSecurityStatus();
  }

  void setKillSwitch(bool engaged) {
    AgentClient().setKillSwitch(engaged);
  }

  void exportAudit() {
    AgentClient().exportAudit();
  }

  Stream<List<dynamic>> get modelsStream => AgentClient().events
      .where((event) => event.type == 'model.list_response')
      .map((event) => event.payload['models'] as List<dynamic>);

  Stream<ZoraEvent> get modelTestStream => AgentClient().events.where(
    (event) => event.type == 'model.test_response',
  );

  Stream<ZoraEvent> get modelAddErrorStream =>
      AgentClient().events.where((event) => event.type == 'model.add_response');

  void fetchModels() {
    AgentClient().fetchModels();
  }

  void testModel({
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
    String? provider,
    String purpose = 'chat',
    bool generateSample = false,
    String? existingId,
  }) {
    AgentClient().testModel(
      name: name,
      endpoint: endpoint,
      apiKey: apiKey,
      modelId: modelId,
      provider: provider,
      purpose: purpose,
      generateSample: generateSample,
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
    String purpose = 'chat',
    Map<String, dynamic>? capability,
  }) {
    AgentClient().addModel(
      name: name,
      endpoint: endpoint,
      apiKey: apiKey,
      modelId: modelId,
      probeId: probeId,
      provider: provider,
      purpose: purpose,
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
    String purpose = 'chat',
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
      purpose: purpose,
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
