/// Settings 数据访问：本机 Agent URL + 模型 endpoint CRUD。
library;

import 'package:shared_preferences/shared_preferences.dart';

import '../../agent_client/agent_endpoint.dart';
import '../../agent_client/agent_transport.dart';

/// The preferred address was rejected by local storage before reconnecting.
final class EndpointSaveException implements Exception {
  const EndpointSaveException();
}

/// Settings persistence and command gateway. Runtime responses are reduced
/// by the application providers, independently of the settings route.
class SettingsRepository {
  SettingsRepository({required this._transport, required this._preferences});

  final AgentTransport _transport;
  final SharedPreferences _preferences;

  bool get isConnected => _transport.isConnected;

  Future<String> loadAgentUrl() async {
    final prefs = _preferences;
    final stored = prefs.getString(AgentEndpoint.prefsKey);
    if (stored == null || stored.trim().isEmpty) {
      return AgentEndpoint.defaultUrl();
    }
    return AgentEndpoint.normalize(stored);
  }

  Future<String> saveAgentUrl(String url) async {
    final normalized = AgentEndpoint.normalize(url);
    final prefs = _preferences;
    if (!await prefs.setString(AgentEndpoint.prefsKey, normalized)) {
      throw const EndpointSaveException();
    }
    return normalized;
  }

  /// Persists the normalized address before starting an explicit handshake.
  /// The returned URL confirms persistence only.
  Future<String> applyAgentUrl(String raw) async {
    final url = await saveAgentUrl(raw);
    _transport.connect(url: url);
    return url;
  }

  /// Requests the current directory without changing the active model.
  void fetchModels() => _transport.fetchModels();

  void fetchSecurityStatus() {
    _transport.fetchSecurityStatus();
  }

  void setKillSwitch(bool engaged) {
    _transport.setKillSwitch(engaged);
  }

  void exportAudit() {
    _transport.exportAudit();
  }

  void testModel({
    String? commandId,
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
    String? provider,
    String purpose = 'chat',
    bool generateSample = false,
    String? existingId,
  }) {
    _transport.testModel(
      commandId: commandId,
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
    String? commandId,
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
    required String probeId,
    String? provider,
    String purpose = 'chat',
    Map<String, dynamic>? capability,
  }) {
    _transport.addModel(
      commandId: commandId,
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
    String? commandId,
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
    _transport.updateModel(
      commandId: commandId,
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
    _transport.activateModel(id);
  }

  void deleteModel(String id) {
    _transport.deleteModel(id);
  }
}
