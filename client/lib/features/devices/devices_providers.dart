import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zora_flutter/app/language_provider.dart';

import '../../agent_client/models.dart';
import '../../app/app_providers.dart';
import '../../app/runtime_events.dart';
import '../runs/immutable_json.dart';
import '../settings/operation_error.dart';
import 'devices_repository.dart';

part 'devices_providers.g.dart';

/// Uses the transport and preference store restored before bootstrap.
@Riverpod(keepAlive: true)
DevicesRepository devicesRepository(Ref ref) => DevicesRepository(
  client: ref.watch(agentTransportProvider),
  preferences: ref.watch(sharedPreferencesProvider),
);

/// Public device information. Credentials and one-time codes are excluded.
final class DeviceState {
  const DeviceState({
    required this.isPaired,
    required this.isConnected,
    this.node,
    this.clients = const [],
    this.error,
  });

  final bool isPaired;
  final bool isConnected;
  final Map<String, dynamic>? node;
  final List<Map<String, dynamic>> clients;
  final String? error;
}

/// Owns device replies through the entire application session. Closing the
/// panel must not lose a pairing response or stop token revocation handling.
@Riverpod(keepAlive: true)
class DeviceSession extends _$DeviceSession {
  late DevicesRepository _repository;
  int _attempt = 0;

  @override
  DeviceState build() {
    _repository = ref.watch(devicesRepositoryProvider);
    final runtime = ref.watch(runtimeEventsProvider);
    final events = runtime.events.listen(_receive);
    final status = runtime.connectionStatus.listen((_) {
      _attempt++;
      state = _initial();
    });
    ref.onDispose(events.cancel);
    ref.onDispose(status.cancel);
    return _initial();
  }

  DeviceState _initial() => DeviceState(
    isPaired: _repository.isPaired,
    isConnected: _repository.isConnected,
  );

  void _message(String? message) {
    state = DeviceState(
      isPaired: _repository.isPaired,
      isConnected: _repository.isConnected,
      node: state.node,
      clients: state.clients,
      error: message,
    );
  }

  /// Requests visible devices only while a panel needs them.
  void refresh() {
    if (_repository.isConnected) _repository.fetchDevices();
  }

  void _startPairing() {
    if (!_repository.isConnected) return;
    _message(null);
    _repository.startPairing();
  }

  /// Derives keys and dispatches once, bound to the original connection.
  Future<void> submitCode(String code) async {
    final attempt = ++_attempt;
    _message(null);
    try {
      final sent = await _repository.pair(
        code,
        strings: ref.read(appStringsProvider),
      );
      if (!sent && ref.mounted && attempt == _attempt) {
        _message(ref.read(appStringsProvider).deviceCodeNotSent);
      }
    } catch (_) {
      if (ref.mounted && attempt == _attempt) {
        _message(ref.read(appStringsProvider).deviceCodeError);
      }
    }
  }

  void revoke(String clientId) {
    if (_repository.isConnected) _repository.revoke(clientId);
  }

  /// Forgetting closes the authenticated connection before any further send.
  Future<void> forgetPairing() async {
    _attempt++;
    try {
      await _repository.clearPairing();
    } catch (_) {
      if (ref.mounted) _message(ref.read(appStringsProvider).deviceClearError);
    }
  }

  // Only retain the public presence fields. Credentials are handled exclusively
  // by the repository, even if a malformed server also puts them in a list.
  Map<String, dynamic> _presence(Map row) => freezeRow({
    for (final field in const [
      'deviceId',
      'clientId',
      'name',
      'role',
      'platform',
      'online',
      'url',
      'pairedAt',
    ])
      if (row.containsKey(field)) field: row[field],
  });

  void _receive(ZoraEvent event) {
    if (event.seq != 0 || event.isReplay || event.payload is! Map) return;
    final p = event.payload as Map;
    switch (event.type) {
      case 'device.list_response':
        final raw = p['clients'];
        state = DeviceState(
          isPaired: _repository.isPaired,
          isConnected: _repository.isConnected,
          node: p['node'] is Map ? _presence(p['node'] as Map) : null,
          clients: raw is List
              ? List.unmodifiable(raw.whereType<Map>().map(_presence))
              : const [],
          error: state.error,
        );
      case 'device.paired':
        final token = p['token'];
        final device = p['device_id'];
        if (p['ok'] == true &&
            token is String &&
            token.isNotEmpty &&
            device is String &&
            device.isNotEmpty) {
          unawaited(_install(token, device, p));
        } else {
          final strings = ref.read(appStringsProvider);
          _message(operationError(strings, p, strings.devicePairError));
        }
      case 'device.error':
        final strings = ref.read(appStringsProvider);
        _message(operationError(strings, p, strings.deviceOperationError));
      case 'error':
        if (const {
          'device.pairing.start',
          'device.pair',
          'device.revoke',
        }.contains(p['command_type'])) {
          final strings = ref.read(appStringsProvider);
          _message(operationError(strings, p, strings.deviceOperationError));
        }
      case 'device.revoked':
        refresh();
      case 'device.hello_ok':
        if (p['ok'] == false && _repository.isPaired) {
          unawaited(forgetPairing());
        }
    }
  }

  Future<void> _install(String token, String deviceId, Map payload) async {
    try {
      await _repository.savePairing(
        token: token,
        deviceId: deviceId,
        nodeEcdhPublicKey: payload['node_ecdh_public_key']?.toString(),
        url: payload['url']?.toString(),
      );
    } catch (_) {
      if (ref.mounted) _message(ref.read(appStringsProvider).deviceSaveError);
    }
  }
}

/// One short-lived desktop pairing offer. Times are Runtime epoch milliseconds.
typedef PairingCode = ({String code, String? qrPayload, int issuedAt});

/// Only the desktop panel that requested an offer may display it. Closing
/// that panel retires its listener and expiry timer without affecting the
/// application session that handles incoming pairing confirmations.
@riverpod
class PairingOffer extends _$PairingOffer {
  Timer? _expiry;
  bool _requested = false;

  @override
  PairingCode? build() {
    final runtime = ref.watch(runtimeEventsProvider);
    final events = runtime.events.listen(_receive);
    final status = runtime.connectionStatus.listen((_) => _clear());
    ref.onDispose(events.cancel);
    ref.onDispose(status.cancel);
    ref.onDispose(() => _expiry?.cancel());
    ref.listen(deviceSessionProvider.select((s) => s.clients), (_, clients) {
      final offer = state;
      if (offer == null) return;
      // Bun consumes its single pending code when a Control pairs. A plain
      // presence change keeps the original pairedAt and leaves the code valid.
      for (final client in clients) {
        final pairedAt = client['pairedAt'];
        if (pairedAt is int && pairedAt >= offer.issuedAt) {
          _clear();
          break;
        }
      }
    });
    return null;
  }

  /// Replaces the displayed offer only on an explicit user request.
  void generate() {
    if (!ref.read(deviceSessionProvider).isConnected) return;
    _clear();
    _requested = true;
    ref.read(deviceSessionProvider.notifier)._startPairing();
  }

  void _clear() {
    _requested = false;
    _expiry?.cancel();
    state = null;
  }

  void _receive(ZoraEvent event) {
    if (!_requested ||
        event.type != 'device.pairing_started' ||
        event.seq != 0 ||
        event.isReplay ||
        event.payload is! Map) {
      return;
    }
    final payload = event.payload as Map;
    final code = payload['code'];
    final expiresAt = payload['expiresAt'];
    if (code is! String || code.isEmpty || expiresAt is! int) return;
    final remaining = expiresAt - DateTime.now().millisecondsSinceEpoch;
    if (remaining <= 0) return;
    _expiry?.cancel();
    _expiry = Timer(Duration(milliseconds: remaining), _clear);
    state = (
      code: code,
      qrPayload: payload['qrPayload']?.toString(),
      issuedAt: event.createdAt,
    );
  }
}
