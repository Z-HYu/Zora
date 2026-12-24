/// Settings 数据访问：本机 Agent URL + 模型 endpoint CRUD。
library;

import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../../agent_client/agent_client.dart';
import '../../agent_client/agent_transport.dart';

class SettingsRepository {
  SettingsRepository({AgentTransport? transport, this._preferences})
    : _transport = transport ?? AgentClient();

  final AgentTransport _transport;
  final SharedPreferences? _preferences;

  Future<String> loadAgentUrl() async {
    final prefs = _preferences ?? await SharedPreferences.getInstance();
    final stored = prefs.getString(AgentEndpoint.prefsKey);
    if (stored == null || stored.trim().isEmpty) {
      return AgentEndpoint.defaultUrl();
    }
    return AgentEndpoint.normalize(stored);
  }

  Future<String> saveAgentUrl(String url) async {
    final normalized = AgentEndpoint.normalize(url);
    final prefs = _preferences ?? await SharedPreferences.getInstance();
    if (!await prefs.setString(AgentEndpoint.prefsKey, normalized)) {
      throw StateError('Could not save the Agent endpoint');
    }
    return normalized;
  }

  void reconnectAgent(String url) {
    _transport.connect(url: url);
  }

  Stream<ZoraEvent> get securityStatusStream => _transport.events.where(
    (event) =>
        event.type == 'security.status_response' ||
        event.type == 'security.kill_changed' ||
        event.type == 'security.policy_response',
  );

  Stream<ZoraEvent> get auditExportStream =>
      _transport.events.where((event) => event.type == 'audit.export_response');

  Stream<ZoraEvent> get securityErrorStream =>
      _transport.events.where((event) => event.type == 'security.error');

  void fetchSecurityStatus() {
    _transport.fetchSecurityStatus();
  }

  void setKillSwitch(bool engaged) {
    AgentClient().setKillSwitch(engaged);
  }

  void exportAudit() {
    AgentClient().exportAudit();
  }

  Stream<List<dynamic>> get modelsStream => _transport.events
      .where((event) => event.type == 'model.list_response')
      .map((event) => event.payload['models'] as List<dynamic>);

  Stream<ZoraEvent> get modelTestStream =>
      _transport.events.where((event) => event.type == 'model.test_response');

  Stream<ZoraEvent> get modelAddErrorStream =>
      _transport.events.where((event) => event.type == 'model.add_response');

  void fetchModels() {
    _transport.fetchModels();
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
