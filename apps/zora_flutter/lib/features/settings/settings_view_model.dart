import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../agent_client/agent_client.dart';
import 'settings_repository.dart';

class SettingsViewModel extends ChangeNotifier {
  final SettingsRepository _repository;
  StreamSubscription<List<dynamic>>? _modelsSubscription;
  StreamSubscription<bool>? _connectionSubscription;

  String _activeTab = 'general'; // 'general', 'devices', 'models'
  List<dynamic> _models = [];
  bool _isLoadingModels = true;

  SettingsViewModel({SettingsRepository? repository})
      : _repository = repository ?? SettingsRepository() {
    _init();
  }

  String get activeTab => _activeTab;
  List<dynamic> get models => _models;
  bool get isLoadingModels => _isLoadingModels;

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

    // Listen to connection status changes and automatically refetch when connected
    _connectionSubscription = AgentClient().connectionStatus.listen((connected) {
      if (connected) {
        _repository.fetchModels();
      }
    });

    // Initial fetch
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

  void addModel({
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
  }) {
    _repository.addModel(
      name: name,
      endpoint: endpoint,
      apiKey: apiKey,
      modelId: modelId,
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
    super.dispose();
  }
}
