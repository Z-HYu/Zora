/// Devices 数据访问：配对 token、client id、Agent 设备命令。
library;

import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../agent_client/agent_client.dart';
import '../../agent_client/command_envelope.dart';

class DevicesRepository {
  static const clientIdKey = 'device_client_id';
  static const tokenKey = 'device_pairing_token';
  static const nodeIdKey = 'device_node_id';
  static const signingSeedKey = 'device_ed25519_seed';
  static const ecdhSeedKey = 'device_x25519_seed';
  static const nodeEcdhKey = 'device_node_ecdh_public';

  DevicesRepository({AgentClient? client}) : _client = client ?? AgentClient();

  final AgentClient _client;

  Stream<ZoraEvent> get events => _client.events;

  Future<String> ensureClientId() async {
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString(clientIdKey);
    if (id == null || id.isEmpty) {
      id =
          'ctl_${DateTime.now().millisecondsSinceEpoch.toRadixString(16)}_${Random().nextInt(1 << 20).toRadixString(16)}';
      await prefs.setString(clientIdKey, id);
    }
    return id;
  }

  String defaultClientName() {
    if (kIsWeb) return 'Web Control';
    if (Platform.isIOS) return 'iPhone';
    if (Platform.isAndroid) return 'Android';
    if (Platform.isMacOS) return 'macOS Control';
    if (Platform.isWindows) return 'Windows Control';
    return 'Control';
  }

  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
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
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(signingSeedKey, bytesToHex(seed));
    return seed;
  }

  Future<List<int>?> loadSigningSeed() async {
    final prefs = await SharedPreferences.getInstance();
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
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(ecdhSeedKey, bytesToHex(seed));
    return seed;
  }

  Future<List<int>?> loadEcdhSeed() async {
    final prefs = await SharedPreferences.getInstance();
    final hex = prefs.getString(ecdhSeedKey);
    if (hex == null || hex.isEmpty) return null;
    try {
      return hexToBytes(hex);
    } catch (_) {
      return null;
    }
  }

  Future<List<int>?> loadNodeEcdhPublicKey() async {
    final prefs = await SharedPreferences.getInstance();
    final hex = prefs.getString(nodeEcdhKey);
    if (hex == null || hex.isEmpty) return null;
    try {
      return hexToBytes(hex);
    } catch (_) {
      return null;
    }
  }

  /// Applies a successful `device.paired` response on its originating socket.
  /// Returns false if the connection changed before activation or while
  /// persisting the credentials. Skip follow-up commands in that case.
  Future<bool> savePairing({
    required String token,
    required String deviceId,
    String? nodeEcdhPublicKey,
  }) async {
    final origin = _client.connectionOrigin;
    final prefs = await SharedPreferences.getInstance();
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
    return pairedOrigin == _client.connectionOrigin;
  }

  Future<void> clearPairing() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(tokenKey);
    await prefs.remove(nodeIdKey);
    await prefs.remove(nodeEcdhKey);
    final clientId = await ensureClientId();
    _client.clearPairing(clientId: clientId);
  }

  void fetchDevices() {
    _client.fetchDevices();
  }

  void startPairing() {
    _client.startPairing();
  }

  Future<void> pair(String code) async {
    final clientId = await ensureClientId();
    final seed = await ensureSigningSeed();
    final ecdhSeed = await ensureEcdhSeed();
    final publicKey = await CommandEnvelope.publicKeyHexFromSeed(seed);
    final ecdhPublicKey = await CommandEnvelope.publicEcdhKeyHexFromSeed(
      ecdhSeed,
    );
    _client.pairDevice(
      code: code.trim(),
      clientId: clientId,
      clientName: defaultClientName(),
      clientPublicKey: publicKey,
      clientEcdhPublicKey: ecdhPublicKey,
    );
  }

  void revoke(String clientId) {
    _client.revokeDevice(clientId);
  }

  void hello() {
    _client.helloDevice();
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
