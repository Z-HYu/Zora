/// Devices 数据访问：配对 token、client id、Agent 设备命令。
library;

import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:i18n/i18n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../agent_client/agent_endpoint.dart';
import '../../agent_client/agent_transport.dart';
import '../../agent_client/command_envelope.dart';

/// Persists pairing material and dispatches device commands through the
/// application transport. Pages only receive public device data.
class DevicesRepository {
  static const clientIdKey = 'device_client_id';
  static const tokenKey = 'device_pairing_token';
  static const nodeIdKey = 'device_node_id';
  static const signingSeedKey = 'device_ed25519_seed';
  static const ecdhSeedKey = 'device_x25519_seed';
  static const nodeEcdhKey = 'device_node_ecdh_public';

  DevicesRepository({required this._client, required this._preferences});

  final AgentTransport _client;
  final SharedPreferences _preferences;

  /// The installed credentials survive a dropped connection.
  bool get isPaired => _client.isPaired;

  /// Whether a command can be submitted on the current socket.
  bool get isConnected => _client.isConnected;

  Future<String> ensureClientId() async {
    final prefs = _preferences;
    var id = prefs.getString(clientIdKey);
    if (id == null || id.isEmpty) {
      id =
          'ctl_${DateTime.now().millisecondsSinceEpoch.toRadixString(16)}_${Random().nextInt(1 << 20).toRadixString(16)}';
      await prefs.setString(clientIdKey, id);
    }
    return id;
  }

  /// Used for new pairings only. Existing device names are never relabeled.
  String defaultClientName([AppLocalizations? strings]) {
    final l10n = strings ?? defaultStrings;
    if (kIsWeb) return l10n.deviceWebControl;
    if (Platform.isIOS) return 'iPhone';
    if (Platform.isAndroid) return 'Android';
    if (Platform.isMacOS) return l10n.deviceDesktopControl('macOS');
    if (Platform.isWindows) return l10n.deviceDesktopControl('Windows');
    return l10n.deviceControl;
  }

  Future<void> restore() async {
    final prefs = _preferences;
    final token = prefs.getString(tokenKey);
    final nodeId = prefs.getString(nodeIdKey);
    final clientId = await ensureClientId();
    if (token != null && token.isNotEmpty && nodeId != null) {
      final seed = await loadSigningSeed();
      final ecdhSeed = await loadEcdhSeed();
      final nodeEcdh = await loadNodeEcdhPublicKey();
      _client.setPairing(
        clientId: clientId,
        token: token,
        deviceId: nodeId,
        signingSeed: seed,
        ecdhSeed: ecdhSeed,
        nodeEcdhPublicKey: nodeEcdh,
      );
    } else {
      _client.setActor(clientId);
    }
  }

  Future<List<int>> ensureSigningSeed() async {
    final existing = await loadSigningSeed();
    if (existing != null) return existing;
    final seed = CommandEnvelope.randomSeed();
    final prefs = _preferences;
    await prefs.setString(signingSeedKey, bytesToHex(seed));
    return seed;
  }

  Future<List<int>?> loadSigningSeed() async {
    final prefs = _preferences;
    final hex = prefs.getString(signingSeedKey);
    if (hex == null || hex.isEmpty) return null;
    try {
      return hexToBytes(hex);
    } catch (_) {
      return null;
    }
  }

  Future<List<int>> ensureEcdhSeed() async {
    final existing = await loadEcdhSeed();
    if (existing != null) return existing;
    final seed = CommandEnvelope.randomSeed();
    final prefs = _preferences;
    await prefs.setString(ecdhSeedKey, bytesToHex(seed));
    return seed;
  }

  Future<List<int>?> loadEcdhSeed() async {
    final prefs = _preferences;
    final hex = prefs.getString(ecdhSeedKey);
    if (hex == null || hex.isEmpty) return null;
    try {
      return hexToBytes(hex);
    } catch (_) {
      return null;
    }
  }

  Future<List<int>?> loadNodeEcdhPublicKey() async {
    final prefs = _preferences;
    final hex = prefs.getString(nodeEcdhKey);
    if (hex == null || hex.isEmpty) return null;
    try {
      return hexToBytes(hex);
    } catch (_) {
      return null;
    }
  }

  /// Installs credentials only on the socket that received `device.paired`.
  /// Returns false if the originating connection was superseded before
  /// activation or during persistence. Already installed credentials survive
  /// a disconnect, so read [isPaired] independently of this result.
  Future<bool> savePairing({
    required String token,
    required String deviceId,
    String? nodeEcdhPublicKey,
    String? url,
  }) async {
    final origin = _client.connectionOrigin;
    final prefs = _preferences;
    final clientId = await ensureClientId();
    final seed = await ensureSigningSeed();
    final ecdhSeed = await ensureEcdhSeed();
    List<int>? nodeEcdh;
    if (nodeEcdhPublicKey != null && nodeEcdhPublicKey.isNotEmpty) {
      try {
        nodeEcdh = hexToBytes(nodeEcdhPublicKey);
      } catch (_) {
        nodeEcdh = null;
      }
    } else {
      nodeEcdh = await loadNodeEcdhPublicKey();
    }
    final applied = _client.setPairing(
      clientId: clientId,
      token: token,
      deviceId: deviceId,
      pairedOn: origin,
      signingSeed: seed,
      ecdhSeed: ecdhSeed,
      nodeEcdhPublicKey: nodeEcdh,
    );
    if (!applied) return false;
    final pairedOrigin = _client.connectionOrigin;
    await Future.wait([
      prefs.setString(tokenKey, token),
      prefs.setString(nodeIdKey, deviceId),
      if (nodeEcdhPublicKey != null && nodeEcdhPublicKey.isNotEmpty)
        prefs.setString(nodeEcdhKey, nodeEcdhPublicKey),
    ]);
    if (pairedOrigin != _client.connectionOrigin) return false;
    if (_client.isConnected) {
      final offered = url != null && url.isNotEmpty
          ? AgentEndpoint.normalize(url)
          : null;
      if (offered != null && offered != _client.serverUrl) {
        _client.connect(url: offered);
      } else {
        _client.helloDevice();
        _client.fetchDevices();
      }
    }
    return true;
  }

  /// Retires the authenticated socket before clearing persistent credentials.
  /// A new connection requires an explicit action by the user.
  Future<void> clearPairing() async {
    _client.clearPairing();
    final prefs = _preferences;
    await Future.wait([
      prefs.remove(tokenKey),
      prefs.remove(nodeIdKey),
      prefs.remove(nodeEcdhKey),
    ]);
  }

  void fetchDevices() {
    _client.fetchDevices();
  }

  void startPairing() {
    _client.startPairing();
  }

  /// Submits [code] once on the current connection. Never forwards a code
  /// to another socket or identity if either changes during key preparation.
  Future<bool> pair(String code, {AppLocalizations? strings}) async {
    if (!isConnected) return false;
    final origin = _client.connectionOrigin;
    final clientId = await ensureClientId();
    final seed = await ensureSigningSeed();
    final ecdhSeed = await ensureEcdhSeed();
    final publicKey = await CommandEnvelope.publicKeyHexFromSeed(seed);
    final ecdhPublicKey = await CommandEnvelope.publicEcdhKeyHexFromSeed(
      ecdhSeed,
    );
    if (origin != _client.connectionOrigin) return false;
    return _client.pairDevice(
      code: code.trim(),
      clientId: clientId,
      clientName: defaultClientName(strings),
      clientPublicKey: publicKey,
      clientEcdhPublicKey: ecdhPublicKey,
    );
  }

  void revoke(String clientId) {
    _client.revokeDevice(clientId);
  }

  Future<bool> sendRemoteRun({
    required String prompt,
    required String runId,
    required String threadId,
    List<Map<String, dynamic>>? input,
  }) {
    return _client.createRun(
      prompt,
      runId: runId,
      threadId: threadId,
      input: input,
    );
  }

  CommandEnvelope buildRunEnvelope({
    required String prompt,
    required String secret,
    required String actorId,
    required String deviceId,
    String privacyMode = 'allow_cloud',
    String? modelId,
    required String runId,
    required String threadId,
  }) {
    return CommandEnvelope.sign(
      commandId: 'cmd_${DateTime.now().microsecondsSinceEpoch}',
      actorId: actorId,
      targetDeviceId: deviceId,
      intent: 'run.create',
      content: [
        {'type': 'text', 'text': prompt},
      ],
      requestedPrivacy: privacyMode,
      expiresAt: DateTime.now().millisecondsSinceEpoch + 60 * 1000,
      secret: secret,
      modelId: modelId,
      runId: runId,
      threadId: threadId,
    );
  }
}
