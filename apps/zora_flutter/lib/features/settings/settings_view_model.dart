/// Settings 页面状态：当前 tab、模型列表、加载态、模型探测。
library;

import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../agent_client/agent_client.dart';
import 'model_parameters.dart';
import 'settings_repository.dart';

class SettingsViewModel extends ChangeNotifier {
  final SettingsRepository _repository;
  StreamSubscription<List<dynamic>>? _modelsSubscription;
  StreamSubscription<bool>? _connectionSubscription;
  StreamSubscription? _testSubscription;
  StreamSubscription? _addErrorSubscription;
  StreamSubscription? _securitySubscription;
  StreamSubscription? _auditSubscription;
  StreamSubscription? _securityErrorSubscription;

  String _activeTab = 'general';
  List<dynamic> _models = [];
  bool _isLoadingModels = true;
  String _agentUrl = AgentEndpoint.defaultUrl();

  bool _isTesting = false;
  String? _probeId;
  Map<String, dynamic>? _probeCapability;
  ModelParameters _parameters = const ModelParameters.empty();
  String? _parameterNotice;
  bool _discardProbe = false;
  String? _testMessage;
  bool _testPassed = false;

  bool _killEngaged = false;
  List<String> _denylist = const [];
  List<String>? _allowlist;
  bool _securityLoading = false;
  bool _exporting = false;
  Map<String, dynamic>? _lastAuditExport;
  String? _securityMessage;

  SettingsViewModel({SettingsRepository? repository})
    : _repository = repository ?? SettingsRepository() {
    _init();
  }

  String get activeTab => _activeTab;
  List<dynamic> get models => _models;
  List<dynamic> get chatModels => _models
      .where((m) => (m is Map ? (m['purpose']?.toString() ?? 'chat') : 'chat') == 'chat')
      .toList(growable: false);
  List<dynamic> get imageModels => _models
      .where((m) => (m is Map ? m['purpose']?.toString() : null) == 'image_generation')
      .toList(growable: false);
  bool get isLoadingModels => _isLoadingModels;
  String get agentUrl => _agentUrl;
  bool get isTesting => _isTesting;
  bool get testPassed => _testPassed;
  String? get probeId => _probeId;
  Map<String, dynamic>? get probeCapability => _probeCapability;
  ModelParameters get parameters => _parameters;
  String? get parameterNotice => _parameterNotice;
  bool get canSaveModel => _testPassed && !_isTesting && _parameters.isValid;

  Map<String, dynamic>? get _saveCapability {
    final capability = _probeCapability;
    if (capability == null) return null;
    return {
      ...capability,
      if (_parameters.fields.isNotEmpty) 'parameters': _parameters.values,
    }..remove('parameter_schema');
  }

  String? get testMessage => _testMessage;
  bool get killEngaged => _killEngaged;
  List<String> get denylist => _denylist;
  List<String>? get allowlist => _allowlist;
  bool get securityLoading => _securityLoading;
  bool get exporting => _exporting;
  Map<String, dynamic>? get lastAuditExport => _lastAuditExport;
  String? get securityMessage => _securityMessage;

  void _init() {
    _modelsSubscription = _repository.modelsStream.listen(
      (updatedModels) {
        _models = updatedModels;
        _isLoadingModels = false;
        notifyListeners();
      },
      onError: (error) {
        if (kDebugMode) {
          print('Error receiving models stream in ViewModel: $error');
        }
      },
    );

    _testSubscription = _repository.modelTestStream.listen((event) {
      _isTesting = false;
      if (_discardProbe) {
        _discardProbe = false;
        notifyListeners();
        return;
      }
      final p = event.payload;
      final ok = p['ok'] == true;
      _testPassed = ok;
      if (ok) {
        _probeId = p['probe_id']?.toString();
        final cap = p['capability'];
        _probeCapability = cap is Map ? Map<String, dynamic>.from(cap) : null;
        _parameters = ModelParameters.fromMetadata(
          _probeCapability ?? const {},
          draft: _parameters.values,
        );
        final checks = p['checks'];
        final disable = checks is Map ? checks['disable_thinking'] : null;
        _parameterNotice = disable is Map
            ? switch (disable['detail']) {
                'reasoning_still_observed' => '关闭思考后模型仍返回推理，当前接口可能忽略了开关。',
                'inconclusive_baseline' => '开启思考时未观察到推理，暂时无法验证开关。',
                'verified' => '已验证此接口可以关闭思考。',
                _ =>
                  _parameters.fields.containsKey('thinking')
                      ? '当前接口未能验证思考开关。'
                      : null,
              }
            : null;
        final ms = p['latency_ms'];
        _testMessage = '测试通过${ms != null ? ' · ${ms}ms' : ''}';
      } else {
        _probeId = null;
        _probeCapability = null;
        final err = p['error'];
        if (err is Map) {
          _testMessage =
              '${err['code'] ?? 'FAILED'}: ${err['message'] ?? '测试失败'}';
        } else {
          _testMessage = '测试失败';
        }
      }
      notifyListeners();
    });

    _addErrorSubscription = _repository.modelAddErrorStream.listen((event) {
      final p = event.payload;
      if (p['ok'] == false) {
        final err = p['error'];
        if (err is Map) {
          _testMessage =
              '${err['code'] ?? 'ADD_FAILED'}: ${err['message'] ?? '添加失败'}';
        }
        notifyListeners();
      }
    });

    _connectionSubscription = AgentClient().connectionStatus.listen((
      connected,
    ) {
      if (connected) {
        _repository.fetchModels();
        if (_activeTab == 'security') {
          _repository.fetchSecurityStatus();
        }
      }
    });

    _securitySubscription = _repository.securityStatusStream.listen((event) {
      _applySecurityPayload(event.payload);
      _securityLoading = false;
      notifyListeners();
    });

    _auditSubscription = _repository.auditExportStream.listen((event) {
      if (event.payload is Map) {
        _lastAuditExport = Map<String, dynamic>.from(event.payload as Map);
      }
      _exporting = false;
      notifyListeners();
    });

    _securityErrorSubscription = _repository.securityErrorStream.listen((
      event,
    ) {
      final p = event.payload;
      _securityMessage = p is Map
          ? p['error']?.toString() ?? '安全操作失败'
          : '安全操作失败';
      _securityLoading = false;
      _exporting = false;
      notifyListeners();
    });

    if (AgentClient().isConnected) {
      _repository.fetchModels();
    }
  }

  void _applySecurityPayload(dynamic raw) {
    if (raw is! Map) return;
    final p = Map<String, dynamic>.from(raw);
    final kill = p['kill'];
    if (kill is Map) {
      _killEngaged = kill['engaged'] == true;
    } else if (p['engaged'] is bool) {
      _killEngaged = p['engaged'] == true;
    }
    final policy = p['policy'] is Map
        ? Map<String, dynamic>.from(p['policy'] as Map)
        : p;
    if (policy.containsKey('denylist') && policy['denylist'] is List) {
      _denylist = (policy['denylist'] as List).map((e) => e.toString()).toList();
    }
    if (policy.containsKey('allowlist')) {
      final allow = policy['allowlist'];
      _allowlist = allow is List
          ? allow.map((e) => e.toString()).toList()
          : null;
    }
  }

  Future<void> loadLocalSettings() async {
    _agentUrl = await _repository.loadAgentUrl();
    notifyListeners();
  }

  Future<void> applyAgentUrl(String raw) async {
    final url = await _repository.saveAgentUrl(raw);
    _repository.reconnectAgent(url);
    _agentUrl = url;
    notifyListeners();
  }

  void changeTab(String tab) {
    if (_activeTab != tab) {
      _activeTab = tab;
      if (tab == 'models') {
        _isLoadingModels = true;
        _repository.fetchModels();
      }
      if (tab == 'security') {
        fetchSecurityStatus();
      }
      notifyListeners();
    }
  }

  void fetchSecurityStatus() {
    _securityLoading = true;
    _securityMessage = null;
    notifyListeners();
    _repository.fetchSecurityStatus();
  }

  void setKillSwitch(bool engaged) {
    _securityLoading = true;
    _securityMessage = null;
    notifyListeners();
    _repository.setKillSwitch(engaged);
  }

  void requestAuditExport() {
    _exporting = true;
    _lastAuditExport = null;
    _securityMessage = null;
    notifyListeners();
    _repository.exportAudit();
  }

  void clearLastAuditExport() {
    _lastAuditExport = null;
  }

  void setModelParameter(String key, Object value) {
    _parameters = _parameters.change(key, value);
    notifyListeners();
  }

  void invalidateProbe({Map? editing, bool keepParameters = false}) {
    if (_isTesting) _discardProbe = true;
    if (!keepParameters) {
      _parameters = ModelParameters.fromMetadata(editing ?? const {});
      _parameterNotice = null;
    }
    _probeId = null;
    _probeCapability = null;
    _testPassed = false;
    _testMessage = null;
    notifyListeners();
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
    _isTesting = true;
    _discardProbe = false;
    _testPassed = false;
    _probeId = null;
    _testMessage = '测试中…';
    notifyListeners();
    _repository.testModel(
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
    String? provider,
    String purpose = 'chat',
  }) {
    final id = _probeId;
    if (id == null || !canSaveModel) {
      _testMessage = '请先通过「测试」再添加';
      notifyListeners();
      return;
    }
    _repository.addModel(
      name: name,
      endpoint: endpoint,
      apiKey: apiKey,
      modelId: modelId,
      probeId: id,
      provider: provider,
      purpose: purpose,
      capability: _saveCapability,
    );
  }

  void updateModel({
    required String id,
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
    String? provider,
    String purpose = 'chat',
  }) {
    final probe = _probeId;
    if (probe == null || !canSaveModel) {
      _testMessage = '请先通过「测试」再保存';
      notifyListeners();
      return;
    }
    _repository.updateModel(
      id: id,
      name: name,
      endpoint: endpoint,
      apiKey: apiKey,
      modelId: modelId,
      probeId: probe,
      provider: provider,
      purpose: purpose,
      capability: _saveCapability,
    );
  }

  void activateModel(String id) {
    _repository.activateModel(id);
  }

  void deleteModel(String id) {
    _repository.deleteModel(id);
  }

  @override
  void dispose() {
    _modelsSubscription?.cancel();
    _connectionSubscription?.cancel();
    _testSubscription?.cancel();
    _addErrorSubscription?.cancel();
    _securitySubscription?.cancel();
    _auditSubscription?.cancel();
    _securityErrorSubscription?.cancel();
    super.dispose();
  }
}
