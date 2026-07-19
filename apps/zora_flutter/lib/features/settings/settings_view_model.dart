/// Settings 页面状态：当前 tab、模型列表、加载态、模型探测。
library;

import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../agent_client/agent_client.dart';
import 'settings_repository.dart';

class SettingsViewModel extends ChangeNotifier {
  final SettingsRepository _repository;
  StreamSubscription<List<dynamic>>? _modelsSubscription;
  StreamSubscription<bool>? _connectionSubscription;
  StreamSubscription? _testSubscription;
  StreamSubscription? _addErrorSubscription;

  String _activeTab = 'general';
  List<dynamic> _models = [];
  bool _isLoadingModels = true;

  bool _isTesting = false;
  String? _probeId;
  Map<String, dynamic>? _probeCapability;
  String? _testMessage;
  bool _testPassed = false;

  SettingsViewModel({SettingsRepository? repository})
      : _repository = repository ?? SettingsRepository() {
    _init();
  }

  String get activeTab => _activeTab;
  List<dynamic> get models => _models;
  bool get isLoadingModels => _isLoadingModels;
  bool get isTesting => _isTesting;
  bool get testPassed => _testPassed;
  String? get probeId => _probeId;
  Map<String, dynamic>? get probeCapability => _probeCapability;
  String? get testMessage => _testMessage;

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
      final p = event.payload;
      final ok = p['ok'] == true;
      _testPassed = ok;
      if (ok) {
        _probeId = p['probe_id']?.toString();
        final cap = p['capability'];
        _probeCapability =
            cap is Map ? Map<String, dynamic>.from(cap) : null;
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

    _connectionSubscription = AgentClient().connectionStatus.listen((connected) {
      if (connected) {
        _repository.fetchModels();
      }
    });

    if (AgentClient().isConnected) {
      _repository.fetchModels();
    }
  }

  void changeTab(String tab) {
    if (_activeTab != tab) {
      _activeTab = tab;
      if (tab == 'models') {
        _isLoadingModels = true;
        _repository.fetchModels();
      }
      notifyListeners();
    }
  }

  void invalidateProbe() {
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
    String? existingId,
  }) {
    _isTesting = true;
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
      existingId: existingId,
    );
  }

  void addModel({
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
    String? provider,
  }) {
    final id = _probeId;
    if (id == null || !_testPassed) {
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
      capability: _probeCapability,
    );
  }

  void updateModel({
    required String id,
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
    String? provider,
  }) {
    final probe = _probeId;
    if (probe == null || !_testPassed) {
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
      capability: _probeCapability,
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
    super.dispose();
  }
}
