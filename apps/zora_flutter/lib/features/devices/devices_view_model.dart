/// Devices 页状态：本机 Node、已配对 Control、配对码。
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../agent_client/agent_client.dart';
import 'devices_repository.dart';

class DevicesViewModel extends ChangeNotifier {
  DevicesViewModel({DevicesRepository? repository})
    : _repository = repository ?? DevicesRepository() {
    _init();
  }

  final DevicesRepository _repository;
  StreamSubscription<ZoraEvent>? _sub;

  Map<String, dynamic>? _node;
  List<Map<String, dynamic>> _clients = const [];
  Map<String, dynamic>? _offer;
  String? _error;
  bool _loading = true;
  bool _paired = AgentClient().isPaired;

  Map<String, dynamic>? get node => _node;
  List<Map<String, dynamic>> get clients => _clients;
  Map<String, dynamic>? get offer => _offer;
  String? get error => _error;
  bool get isLoading => _loading;
  bool get isPaired => _paired;
  String? get pairingCode => _offer?['code']?.toString();
  String? get qrPayload => _offer?['qrPayload']?.toString();

  void _init() {
    _sub = _repository.events.listen(_onEvent);
    _repository.fetchDevices();
  }

  void refresh() {
    _loading = true;
    notifyListeners();
    _repository.fetchDevices();
  }

  void startPairing() {
    _error = null;
    _repository.startPairing();
    notifyListeners();
  }

  Future<void> submitCode(String code) async {
    _error = null;
    notifyListeners();
    await _repository.pair(code);
  }

  void revoke(String clientId) {
    _repository.revoke(clientId);
  }

  Future<void> forgetPairing() async {
    await _repository.clearPairing();
    _paired = false;
    notifyListeners();
  }

  void _onEvent(ZoraEvent event) {
    switch (event.type) {
      case 'device.list_response':
        if (event.payload is! Map) return;
        final p = Map<String, dynamic>.from(event.payload as Map);
        _node = p['node'] is Map
            ? Map<String, dynamic>.from(p['node'] as Map)
            : null;
        final raw = p['clients'];
        _clients = raw is List
            ? raw
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList()
            : const [];
        _loading = false;
        notifyListeners();
        return;
      case 'device.pairing_started':
        if (event.payload is Map) {
          _offer = Map<String, dynamic>.from(event.payload as Map);
          _error = null;
          notifyListeners();
        }
        return;
      case 'device.paired':
        if (event.payload is! Map) return;
        final p = Map<String, dynamic>.from(event.payload as Map);
        final token = p['token']?.toString() ?? '';
        final deviceId = p['device_id']?.toString() ?? '';
        if (p['ok'] == true && token.isNotEmpty && deviceId.isNotEmpty) {
          final url = p['url']?.toString();
          unawaited(
            _repository
                .savePairing(
                  token: token,
                  deviceId: deviceId,
                  nodeEcdhPublicKey: p['node_ecdh_public_key']?.toString(),
                )
                .then((saved) {
                  if (!saved) return;
                  final offered = (url != null && url.isNotEmpty)
                      ? AgentEndpoint.normalize(url)
                      : null;
                  if (offered != null && offered != AgentClient().serverUrl) {
                    AgentClient().connect(url: offered);
                  } else {
                    _repository.hello();
                  }
                  _repository.fetchDevices();
                  if (_sub == null) return;
                  _paired = true;
                  _error = null;
                  notifyListeners();
                }),
          );
          return;
        } else {
          _error = p['error']?.toString() ?? '配对失败';
        }
        notifyListeners();
        return;
      case 'device.error':
        _error = (event.payload is Map)
            ? (event.payload as Map)['error']?.toString()
            : '配对失败';
        notifyListeners();
        return;
      case 'device.revoked':
        _repository.fetchDevices();
        return;
      case 'device.hello_ok':
        if (event.payload is Map && (event.payload as Map)['ok'] == false) {
          _paired = false;
          unawaited(_repository.clearPairing());
          notifyListeners();
        }
        return;
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _sub = null;
    super.dispose();
  }
}
