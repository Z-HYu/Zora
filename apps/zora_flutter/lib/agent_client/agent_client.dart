/// Agent Runtime 传输层（Flutter ↔ Bun WebSocket）。
///
/// # 本文件包含
/// - [AgentClient] handles explicit connections and command dispatch.
/// - 解析下行 JSON → [ZoraEvent]，广播到 [events]
/// - re-export：[models]、[event_reducer]（方便一处 import）
///
/// # 不包含
/// - UI 状态（交给 [EventReducer] 和各功能的 Riverpod Provider）
/// - Agent Loop / Policy（在 `core/zora_agent`）
///
/// # 未来扩展
/// - 新 command：在此增加类型安全方法，feature Repository 再包装一层
/// - 多 endpoint / 鉴权头：改 `_serverUrl` 与 connect 参数，勿散落到 Widget
/// - Unix socket / named pipe：只改本类 transport，保持 event 模型不变
/// - 测试：用 [eventController] 注入事件；生产代码勿用
///
/// 默认 URL 见 [AgentEndpoint]。用户覆盖保存在 Settings。
///
/// 详见 `lib/README.md`。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'agent_endpoint.dart';
import 'agent_transport.dart';
import 'command_envelope.dart';
import 'models.dart';

export 'agent_endpoint.dart';
export 'models.dart';
export 'event_reducer.dart';

typedef _Origin = ({int generation, Object scope});

/// Production WebSocket implementation of [AgentTransport].
///
/// Each instance owns its socket, credentials and event streams. The
/// application root creates and disposes the instance that its repositories
/// borrow. Connection generations invalidate stale handshakes and callbacks
/// after replacement or disposal. A write only confirms local dispatch.
class AgentClient implements AgentTransport {
  /// Creates a disconnected, unpaired transport with an independent scope.
  AgentClient();

  String? _locale;

  @override
  void setLocale(String languageCode) {
    _locale = languageCode;
  }

  WebSocket? _socket;
  final _eventController = StreamController<ZoraEvent>.broadcast();
  // A paused broadcast listener may resume after a socket or identity switch.
  // Keep transport metadata outside the serializable event envelope.
  final _eventOrigins = Expando<_Origin>();
  _Origin get _origin => (generation: _generation, scope: _runScope);

  final _connectionController =
      StreamController<
        ({AgentConnection snapshot, bool? status, _Origin origin})
      >.broadcast();
  ConnectionPhase _phase = ConnectionPhase.disconnected;

  @override
  Stream<ZoraEvent> get events => _eventController.stream.where((event) {
    final origin = _eventOrigins[event];
    return origin == null || origin == _origin;
  });
  @override
  Stream<bool> get connectionStatus => _connectionController.stream
      .where(
        (change) =>
            change.status != null &&
            change.origin.scope == _runScope &&
            (change.status == false || change.origin.generation == _generation),
      )
      .map((change) => change.status!);

  @override
  AgentConnection get connection => (url: _serverUrl, phase: _phase);

  @override
  Stream<AgentConnection> get connectionChanges =>
      _connectionController.stream.map((change) => change.snapshot);

  void _publishConnection(ConnectionPhase phase, {bool? status}) {
    _phase = phase;
    _connectionController.add((
      snapshot: connection,
      status: status,
      origin: _origin,
    ));
  }

  @visibleForTesting
  StreamController<ZoraEvent> get eventController => _eventController;

  @override
  bool get isConnected =>
      _socket != null && _socket!.readyState == WebSocket.open;

  bool _disposed = false;
  int _generation = 0;
  Object _runScope = Object();
  bool _hasConnected = false;

  @override
  Object get runScope => _runScope;

  /// Opaque identity of the current socket generation and pairing scope.
  /// Capture it when handling `device.paired`, before awaiting local storage.
  @override
  Object get connectionOrigin => _origin;

  String _serverUrl = AgentEndpoint.defaultUrl();
  String _actorId = 'user_local';
  String _targetDeviceId = 'device_local';
  String? _pairingToken;
  List<int>? _signingSeed;
  List<int>? _ecdhSeed;
  List<int>? _nodeEcdhPublicKey;

  @override
  String get serverUrl => _serverUrl;

  String get actorId => _actorId;
  String get targetDeviceId => _targetDeviceId;
  @override
  bool get supportsSkillManagement =>
      !isPaired && (Platform.isMacOS || Platform.isLinux || Platform.isWindows);
  @override
  bool get isPaired => _pairingToken != null && _pairingToken!.isNotEmpty;

  /// Selects a local actor without inheriting another actor's credentials.
  @override
  void setActor(String clientId) {
    if (_actorId != clientId) clearPairing(clientId: clientId);
  }

  void _changeIdentity({bool pairedOnSocket = false}) {
    _runScope = Object();
    if (_disposed) return;
    // Runtime identifies the existing socket before returning device.paired.
    // Leaving that identity must also retire the authenticated connection.
    if (!pairedOnSocket &&
        (_socket != null || _phase == ConnectionPhase.connecting)) {
      _socket?.close();
      _handleDisconnect();
      return;
    }
    _publishConnection(_phase, status: isConnected);
  }

  /// Installs restored credentials or a pairing confirmed by [pairedOn].
  /// A stale confirmation returns false without changing the current identity.
  /// Only a confirmation from the current socket can keep that socket open.
  @override
  bool setPairing({
    required String clientId,
    required String token,
    required String deviceId,
    Object? pairedOn,
    List<int>? signingSeed,
    List<int>? ecdhSeed,
    List<int>? nodeEcdhPublicKey,
  }) {
    if (_disposed || (pairedOn != null && pairedOn != _origin)) return false;
    final changed =
        _actorId != clientId ||
        _pairingToken != token ||
        _targetDeviceId != deviceId;
    _actorId = clientId;
    _pairingToken = token;
    _targetDeviceId = deviceId;
    if (signingSeed != null) _signingSeed = signingSeed;
    if (ecdhSeed != null) _ecdhSeed = ecdhSeed;
    if (nodeEcdhPublicKey != null) _nodeEcdhPublicKey = nodeEcdhPublicKey;
    if (changed) _changeIdentity(pairedOnSocket: pairedOn != null);
    return true;
  }

  @override
  void clearPairing({String? clientId}) {
    final changed = isPaired || (clientId != null && clientId != _actorId);
    _pairingToken = null;
    _signingSeed = null;
    _ecdhSeed = null;
    _nodeEcdhPublicKey = null;
    _targetDeviceId = 'device_local';
    if (clientId != null) _actorId = clientId;
    if (changed) _changeIdentity();
  }

  @override
  void connect({String? url}) {
    if (_disposed) throw StateError('AgentClient is disposed');
    final nextUrl = url == null ? _serverUrl : AgentEndpoint.normalize(url);
    final changed = nextUrl != _serverUrl;
    if (changed) {
      _serverUrl = nextUrl;
      _runScope = Object();
    }
    _generation++;
    final previous = _socket;
    _socket = null;
    _publishConnection(
      ConnectionPhase.connecting,
      status: previous != null || (changed && _hasConnected) ? false : null,
    );
    previous?.close();
    unawaited(_connect(_generation));
  }

  Future<void> _connect(int generation) async {
    final url = _serverUrl;
    try {
      if (kDebugMode) {
        print('Connecting to Zora Agent Runtime at $url...');
      }
      final socket = await WebSocket.connect(url)
          .timeout(const Duration(seconds: 5));
      if (generation != _generation) {
        try {
          await socket.close();
        } catch (_) {}
        return;
      }
      _socket = socket;
      _hasConnected = true;
      _publishConnection(ConnectionPhase.connected, status: true);
      if (kDebugMode) {
        print('Connected to Zora Agent Runtime.');
      }

      socket.listen(
        (data) {
          if (generation != _generation) return;
          _handleMessage(data);
        },
        onError: (err) {
          if (generation != _generation) return;
          if (kDebugMode) {
            print('WebSocket Error: $err');
          }
          _handleDisconnect();
        },
        onDone: () {
          if (generation != _generation) return;
          if (kDebugMode) {
            print('WebSocket connection closed.');
          }
          _handleDisconnect();
        },
      );
      helloDevice();
    } catch (e) {
      if (generation != _generation) return;
      if (kDebugMode) {
        print('Failed to connect to agent: $e');
      }
      _handleDisconnect();
    }
  }

  void _handleMessage(dynamic data) {
    try {
      final decoded = jsonDecode(data as String) as Map<String, dynamic>;
      final event = ZoraEvent.fromJson(decoded);
      _eventOrigins[event] = _origin;
      _eventController.add(event);
    } catch (e) {
      if (kDebugMode) {
        // A malformed device or model frame can still contain credentials.
        print('Error parsing Runtime event: ${e.runtimeType}');
      }
    }
  }

  void _handleDisconnect() {
    // Ignore a trailing onDone after onError for the same socket.
    _generation++;
    _socket = null;
    _publishConnection(ConnectionPhase.disconnected, status: false);
  }

  /// Serializes and attempts to write a command envelope.
  ///
  /// An omitted [commandId] generates a local identifier; [actorId] and
  /// [targetDeviceId] route the request, and [type] determines the payload
  /// schema. Returns false while disconnected and true on local dispatch.
  /// Serialization or a socket write can throw. No Runtime acknowledgment,
  /// execution confirmation, or automatic retransmission is implied.
  bool sendCommand({
    String? commandId,
    required String type,
    required String actorId,
    required String targetDeviceId,
    required Map<String, dynamic> payload,
  }) {
    if (!isConnected) {
      if (kDebugMode) {
        print('Cannot send command. Not connected. type=$type');
      }
      return false;
    }

    final command = {
      'command_id': commandId ?? 'cmd_${DateTime.now().microsecondsSinceEpoch}',
      'type': type,
      'created_at': DateTime.now().millisecondsSinceEpoch,
      'actor_id': actorId,
      'locale': ?_locale,
      'target_device_id': targetDeviceId,
      'payload': payload,
    };

    final message = jsonEncode(command);
    if (kDebugMode) {
      print('Sending command: $type');
    }
    _socket!.add(message);
    return true;
  }

  @override
  bool sendPluginCommand({
    required String commandId,
    required String type,
    required Map<String, dynamic> payload,
  }) {
    final host = Uri.tryParse(serverUrl)?.host;
    if (isPaired ||
        !const {'127.0.0.1', 'localhost', '::1'}.contains(host) ||
        !const {
          'plugin.open',
          'plugin.start',
          'plugin.cancel',
        }.contains(type)) {
      return false;
    }
    return _request(type, payload, commandId: commandId);
  }

  bool _request(
    String type,
    Map<String, dynamic> payload, {
    String? commandId,
  }) {
    return sendCommand(
      commandId: commandId,
      type: type,
      actorId: _actorId,
      targetDeviceId: _targetDeviceId,
      payload: payload,
    );
  }

  @override
  void fetchThreads({String? commandId}) =>
      _request('thread.list', {}, commandId: commandId);

  @override
  Future<bool> createThread(
    String threadId, {
    String? title,
    String? commandId,
  }) async => _request('thread.create', {
    'thread_id': threadId,
    'title': ?title,
  }, commandId: commandId);

  @override
  Future<bool> renameThread(
    String threadId,
    String title, {
    String? commandId,
  }) async => _request('thread.rename', {
    'thread_id': threadId,
    'title': title,
  }, commandId: commandId);

  @override
  Future<bool> deleteThread(String threadId, {String? commandId}) async =>
      _request('thread.delete', {'thread_id': threadId}, commandId: commandId);

  @override
  void fetchThreadMessages(
    String threadId, {
    String? beforeId,
    String? commandId,
  }) => _request('thread.messages', {
    'thread_id': threadId,
    'before_id': ?beforeId,
  }, commandId: commandId);

  @override
  void fetchRuns(String threadId) =>
      _request('run.list', {'thread_id': threadId});

  @override
  void fetchPendingApprovals({String? commandId}) =>
      _request('approval.list', {}, commandId: commandId);

  @override
  void fetchModels() {
    sendCommand(
      type: 'model.list',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {},
    );
  }

  @override
  bool sendSkillCommand({
    required String commandId,
    required String type,
    required Map<String, dynamic> payload,
  }) {
    if (!type.startsWith('skill.')) throw ArgumentError.value(type, 'type');
    return _request(type, payload, commandId: commandId);
  }

  @override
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
    sendCommand(
      commandId: commandId,
      type: 'model.test',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {
        'name': name,
        'endpoint': endpoint,
        'api_key': apiKey,
        'model_id': modelId,
        'purpose': purpose,
        if (generateSample) 'generate_sample': true,
        'provider': ?provider,
        'id': ?existingId,
      },
    );
  }

  @override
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
    sendCommand(
      commandId: commandId,
      type: 'model.add',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {
        'name': name,
        'endpoint': endpoint,
        'api_key': apiKey,
        'model_id': modelId,
        'probe_id': probeId,
        'purpose': purpose,
        'provider': ?provider,
        'capability': ?capability,
      },
    );
  }

  @override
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
    sendCommand(
      commandId: commandId,
      type: 'model.update',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {
        'id': id,
        'name': name,
        'endpoint': endpoint,
        'api_key': apiKey,
        'model_id': modelId,
        'probe_id': probeId,
        'purpose': purpose,
        'provider': ?provider,
        'capability': ?capability,
      },
    );
  }

  @override
  void revealArtifact(String path) {
    sendCommand(
      type: 'artifact.reveal',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {'path': path},
    );
  }

  @override
  void activateModel(String id) {
    sendCommand(
      type: 'model.activate',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {'id': id},
    );
  }

  @override
  void deleteModel(String id) {
    sendCommand(
      type: 'model.delete',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {'id': id},
    );
  }

  @override
  void replayRun(
    String runId, {
    required String commandId,
    required int fromSeq,
    int? throughSeq,
  }) {
    _request('events.replay', {
      'run_id': runId,
      'replay_version': 2,
      'from_seq': fromSeq,
      'through_seq': ?throughSeq,
    }, commandId: commandId);
  }

  @override
  Future<bool> cancelRun(String runId, {String? commandId}) async =>
      _request('run.cancel', {'run_id': runId}, commandId: commandId);

  @override
  Future<bool> pauseRun(String runId, {String? commandId}) async =>
      _request('run.pause', {'run_id': runId}, commandId: commandId);

  @override
  Future<bool> resumeRun(String runId, {String? commandId}) async =>
      _request('run.resume', {'run_id': runId}, commandId: commandId);

  @override
  Future<bool> setRunModel(
    String runId,
    String modelId, {
    String? commandId,
  }) async => _request('run.model.set', {
    'run_id': runId,
    'model_id': modelId,
  }, commandId: commandId);

  /// See [AgentTransport.createRun] for dispatch and completion semantics.
  ///
  /// Local dispatch forwards Skill metadata. The paired-device path signs or
  /// seals a remote command without forwarding that metadata.
  @override
  Future<bool> createRun(
    String prompt, {
    required String runId,
    required String threadId,
    String? commandId,
    Map<String, dynamic>? skillSelection,
    List<Map<String, dynamic>>? input,
    String? modelId,
    String privacyMode = 'allow_cloud',
  }) async {
    final parts =
        input ??
        [
          {'type': 'text', 'text': prompt},
        ];
    if (isPaired) {
      return sendRemoteRun(
        commandId: commandId,
        prompt: prompt,
        runId: runId,
        threadId: threadId,
        input: parts,
        modelId: modelId,
        privacyMode: privacyMode,
      );
    }
    return _request('run.create', {
      'input': parts,
      'skill_selection': ?skillSelection,
      'privacy_mode': privacyMode,
      'run_id': runId,
      'thread_id': threadId,
      'model_id': ?modelId,
    }, commandId: commandId);
  }

  /// Signs or seals a single remote execution. Use the same [commandId] for
  /// transport-level errors and replies about the authenticated payload.
  Future<bool> sendRemoteRun({
    String? commandId,
    required String prompt,
    required String runId,
    required String threadId,
    List<Map<String, dynamic>>? input,
    String? modelId,
    String privacyMode = 'allow_cloud',
  }) async {
    final token = _pairingToken;
    if (token == null || token.isEmpty) return false;
    final parts =
        input ??
        [
          {'type': 'text', 'text': prompt},
        ];
    commandId ??=
        'cmd_${DateTime.now().microsecondsSinceEpoch}_${Random().nextInt(1 << 32).toRadixString(16)}';
    final expiresAt = DateTime.now().millisecondsSinceEpoch + 60 * 1000;
    final seed = _signingSeed;
    final ecdhSeed = _ecdhSeed;
    final nodeEcdh = _nodeEcdhPublicKey;
    if (seed != null &&
        seed.length == 32 &&
        ecdhSeed != null &&
        ecdhSeed.length == 32 &&
        nodeEcdh != null &&
        nodeEcdh.length == 32) {
      return _sendSealedRemoteRun(
        commandId: commandId,
        parts: parts,
        privacyMode: privacyMode,
        expiresAt: expiresAt,
        seed: seed,
        ecdhSeed: ecdhSeed,
        nodeEcdhPublicKey: nodeEcdh,
        modelId: modelId,
        runId: runId,
        threadId: threadId,
      );
    }
    final env = CommandEnvelope.sign(
      commandId: commandId,
      actorId: _actorId,
      targetDeviceId: _targetDeviceId,
      intent: 'run.create',
      content: parts,
      requestedPrivacy: privacyMode,
      expiresAt: expiresAt,
      secret: token,
      modelId: modelId,
      runId: runId,
      threadId: threadId,
    );
    return _request('device.command', env.toJson(), commandId: env.commandId);
  }

  Future<bool> _sendSealedRemoteRun({
    required String commandId,
    required List<Map<String, dynamic>> parts,
    required String privacyMode,
    required int expiresAt,
    required List<int> seed,
    required List<int> ecdhSeed,
    required List<int> nodeEcdhPublicKey,
    String? modelId,
    required String runId,
    required String threadId,
  }) async {
    try {
      final origin = _origin;
      final env = await CommandEnvelope.seal(
        commandId: commandId,
        actorId: _actorId,
        targetDeviceId: _targetDeviceId,
        intent: 'run.create',
        content: parts,
        requestedPrivacy: privacyMode,
        expiresAt: expiresAt,
        privateKeySeed: seed,
        ecdhPrivateSeed: ecdhSeed,
        peerEcdhPublicKey: nodeEcdhPublicKey,
        modelId: modelId,
        runId: runId,
        threadId: threadId,
      );
      if (origin != _origin) return false;
      return _request('device.command', env.toJson(), commandId: env.commandId);
    } catch (err) {
      if (kDebugMode) {
        print('Failed to seal remote command: $err');
      }
      return false;
    }
  }

  @override
  void fetchDevices() {
    sendCommand(
      type: 'device.list',
      actorId: _actorId,
      targetDeviceId: _targetDeviceId,
      payload: {},
    );
  }

  @override
  void startPairing() {
    sendCommand(
      type: 'device.pairing.start',
      actorId: _actorId,
      targetDeviceId: _targetDeviceId,
      payload: {},
    );
  }

  /// Sends a single pairing request. A successful write must still be
  /// confirmed by `device.paired` on this connection.
  @override
  bool pairDevice({
    required String code,
    required String clientId,
    required String clientName,
    String? clientPublicKey,
    String? clientEcdhPublicKey,
  }) {
    return sendCommand(
      type: 'device.pair',
      actorId: clientId,
      targetDeviceId: _targetDeviceId,
      payload: {
        'code': code,
        'client_id': clientId,
        'client_name': clientName,
        if (clientPublicKey != null && clientPublicKey.isNotEmpty)
          'client_public_key': clientPublicKey,
        if (clientEcdhPublicKey != null && clientEcdhPublicKey.isNotEmpty)
          'client_ecdh_public_key': clientEcdhPublicKey,
      },
    );
  }

  @override
  void helloDevice() {
    final token = _pairingToken;
    if (token == null || token.isEmpty) return;
    sendCommand(
      type: 'device.hello',
      actorId: _actorId,
      targetDeviceId: _targetDeviceId,
      payload: {'token': token, 'client_id': _actorId},
    );
  }

  @override
  void revokeDevice(String clientId) {
    sendCommand(
      type: 'device.revoke',
      actorId: _actorId,
      targetDeviceId: _targetDeviceId,
      payload: {'client_id': clientId},
    );
  }

  @override
  Future<bool> resolveApproval(
    String approvalId,
    String decision, {
    required String runId,
    required String toolCallId,
    String? commandId,
  }) async {
    return _request('approval.resolve', {
      'run_id': runId,
      'tool_call_id': toolCallId,
      'approval_id': approvalId,
      'decision': decision,
    }, commandId: commandId);
  }

  @override
  void fetchSecurityStatus() {
    sendCommand(
      type: 'security.status',
      actorId: _actorId,
      targetDeviceId: _targetDeviceId,
      payload: {},
    );
  }

  @override
  void setKillSwitch(bool engaged, {String? reason}) {
    sendCommand(
      type: engaged ? 'security.kill' : 'security.resume',
      actorId: _actorId,
      targetDeviceId: _targetDeviceId,
      payload: engaged && reason != null ? {'reason': reason} : {},
    );
  }

  @override
  void exportAudit({int? since, int? until, int? limit}) {
    sendCommand(
      type: 'audit.export',
      actorId: _actorId,
      targetDeviceId: _targetDeviceId,
      payload: {'since': ?since, 'until': ?until, 'limit': ?limit},
    );
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    ++_generation;
    final socket = _socket;
    _socket = null;
    socket?.close();
    _phase = ConnectionPhase.disconnected;
    _eventController.close();
    _connectionController.close();
  }
}
