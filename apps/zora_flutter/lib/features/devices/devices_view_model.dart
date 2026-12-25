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
  StreamSubscription<bool>? _connectionSub;

  Map<String, dynamic>? _node;
  List<Map<String, dynamic>> _clients = const [];
  Map<String, dynamic>? _offer;
  String? _error;
  bool _loading = true;

  Map<String, dynamic>? get node => _node;
  List<Map<String, dynamic>> get clients => _clients;
  Map<String, dynamic>? get offer => _offer;
  String? get error => _error;
  bool get isLoading => _loading;

  /// Installed credentials and current connectivity are independent.
  bool get isPaired => _repository.isPaired;
  bool get isConnected => _repository.isConnected;
  String? get pairingCode => _offer?['code']?.toString();
  String? get qrPayload => _offer?['qrPayload']?.toString();

  void _init() {
    _sub = _repository.events.listen(_onEvent);
    _connectionSub = _repository.connectionStatus.listen((connected) {
      if (!connected) {
        _node = null;
        _clients = const [];
        _offer = null;
      } else if (!isPaired) {
        // Paired reconnects receive the list with the hello response.
        _repository.fetchDevices();
      }
      notifyListeners();
    });
    if (isConnected) _repository.fetchDevices();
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
    final sent = await _repository.pair(code);
    if (!sent && _sub != null) {
      _error = '配对码未发送，请确认连接后重试。';
      notifyListeners();
    }
  }

  void revoke(String clientId) {
    _repository.revoke(clientId);
  }

  Future<void> forgetPairing() => _repository.clearPairing();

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
          _error = null;
          unawaited(
            _repository.savePairing(
              token: token,
              deviceId: deviceId,
              nodeEcdhPublicKey: p['node_ecdh_public_key']?.toString(),
              url: p['url']?.toString(),
            ),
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
          unawaited(_repository.clearPairing());
        }
        return;
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _sub = null;
    _connectionSub?.cancel();
    super.dispose();
  }
}
