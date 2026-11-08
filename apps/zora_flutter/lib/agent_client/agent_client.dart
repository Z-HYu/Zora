/// Agent Runtime 传输层（Flutter ↔ Bun WebSocket）。
///
/// # 本文件包含
/// - [AgentClient] 单例：连接、重连、`sendCommand`、领域快捷方法
/// - 解析下行 JSON → [ZoraEvent]，广播到 [events]
/// - re-export：[models]、[event_reducer]（方便一处 import）
///
/// # 不包含
/// - UI 状态（交给 [EventReducer] + feature ViewModel）
/// - Agent Loop / Policy（在 `core/zora_agent`）
///
/// # 未来扩展
/// - 新 command：在此增加类型安全方法，feature Repository 再包装一层
/// - 多 endpoint / 鉴权头：改 `_serverUrl` 与 connect 参数，勿散落到 Widget
/// - Unix socket / named pipe：只改本类 transport，保持 event 模型不变
/// - 测试：用 [eventController] 注入事件；生产代码勿用
///
/// 详见 `lib/README.md`。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

import 'models.dart';

export 'models.dart';
export 'event_reducer.dart';

/// 与本地 Bun Agent Runtime 通信的唯一 Client。
///
/// Widget 不应直接依赖本类的事件流做 reduce；请经 ViewModel。
class AgentClient {
  static final AgentClient _instance = AgentClient._internal();
  factory AgentClient() => _instance;
  AgentClient._internal();

  WebSocket? _socket;
  final _eventController = StreamController<ZoraEvent>.broadcast();
  final _connectionController = StreamController<bool>.broadcast();

  Stream<ZoraEvent> get events => _eventController.stream;
  Stream<bool> get connectionStatus => _connectionController.stream;

  @visibleForTesting
  StreamController<ZoraEvent> get eventController => _eventController;

  bool get isConnected =>
      _socket != null && _socket!.readyState == WebSocket.open;

  Timer? _reconnectTimer;
  String _serverUrl = 'ws://127.0.0.1:8080';

  void connect({String? url}) {
    if (url != null) {
      _serverUrl = url;
    }
    _reconnectTimer?.cancel();
    _connect();
  }

  Future<void> _connect() async {
    if (isConnected) return;

    try {
      if (kDebugMode) {
        print('Connecting to Zora Agent Runtime at $_serverUrl...');
      }
      _socket = await WebSocket.connect(
        _serverUrl,
      ).timeout(const Duration(seconds: 5));
      _connectionController.add(true);
      if (kDebugMode) {
        print('Connected to Zora Agent Runtime.');
      }

      _socket!.listen(
        (data) {
          _handleMessage(data);
        },
        onError: (err) {
          if (kDebugMode) {
            print('WebSocket Error: $err');
          }
          _handleDisconnect();
        },
        onDone: () {
          if (kDebugMode) {
            print('WebSocket connection closed.');
          }
          _handleDisconnect();
        },
      );
    } catch (e) {
      if (kDebugMode) {
        print('Failed to connect to agent: $e');
      }
      _handleDisconnect();
    }
  }

  void _handleMessage(dynamic data) {
    try {
      final decoded = jsonDecode(data as String) as Map<String, dynamic>;
      if (decoded['type'] == 'error') {
        if (kDebugMode) {
          print('Agent error: ${decoded['payload']}');
        }
        return;
      }
      final event = ZoraEvent.fromJson(decoded);
      _eventController.add(event);
    } catch (e) {
      if (kDebugMode) {
        print('Error parsing event: $e. Raw: $data');
      }
    }
  }

  void _handleDisconnect() {
    _socket = null;
    _connectionController.add(false);

    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 3), () {
      if (kDebugMode) {
        print('Attempting to reconnect...');
      }
      _connect();
    });
  }

  /// Returns false if the command could not be sent (e.g. disconnected).
  bool sendCommand({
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
      'command_id': 'cmd_${DateTime.now().millisecondsSinceEpoch}',
      'type': type,
      'created_at': DateTime.now().millisecondsSinceEpoch,
      'actor_id': actorId,
      'target_device_id': targetDeviceId,
      'payload': payload,
    };

    final message = jsonEncode(command);
    if (kDebugMode) {
      print('Sending command: $message');
    }
    _socket!.add(message);
    return true;
  }

  void fetchRuns() {
    sendCommand(
      type: 'run.list',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {},
    );
  }

  void deleteRun(String runId) {
    sendCommand(
      type: 'run.delete',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {'run_id': runId},
    );
  }

  void fetchPendingApprovals() {
    sendCommand(
      type: 'approval.list',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {},
    );
  }

  void fetchModels() {
    sendCommand(
      type: 'model.list',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {},
    );
  }

  void fetchSkills() {
    sendCommand(
      type: 'skill.list',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {},
    );
  }

  void toggleSkill(String skillId, bool enabled) {
    sendCommand(
      type: 'skill.toggle',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {'id': skillId, 'enabled': enabled},
    );
  }

  void testModel({
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
    String? provider,
    String? existingId,
  }) {
    sendCommand(
      type: 'model.test',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {
        'name': name,
        'endpoint': endpoint,
        'api_key': apiKey,
        'model_id': modelId,
        if (provider != null) 'provider': provider,
        if (existingId != null) 'id': existingId,
      },
    );
  }

  void addModel({
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
    required String probeId,
    String? provider,
    Map<String, dynamic>? capability,
  }) {
    sendCommand(
      type: 'model.add',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {
        'name': name,
        'endpoint': endpoint,
        'api_key': apiKey,
        'model_id': modelId,
        'probe_id': probeId,
        if (provider != null) 'provider': provider,
        if (capability != null) 'capability': capability,
      },
    );
  }

  void updateModel({
    required String id,
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
    required String probeId,
    String? provider,
    Map<String, dynamic>? capability,
  }) {
    sendCommand(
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
        if (provider != null) 'provider': provider,
        if (capability != null) 'capability': capability,
      },
    );
  }

  void activateModel(String id) {
    sendCommand(
      type: 'model.activate',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {'id': id},
    );
  }

  void deleteModel(String id) {
    sendCommand(
      type: 'model.delete',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {'id': id},
    );
  }

  void replayRun(String runId) {
    sendCommand(
      type: 'events.replay',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {'run_id': runId, 'from_seq': 0},
    );
  }

  void pauseRun(String runId) {
    sendCommand(
      type: 'run.pause',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {'run_id': runId},
    );
  }

  void resumeRun(String runId) {
    sendCommand(
      type: 'run.resume',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {'run_id': runId},
    );
  }

  void setRunModel(String runId, String modelId) {
    sendCommand(
      type: 'run.model.set',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {'run_id': runId, 'model_id': modelId},
    );
  }

  /// Returns false if not connected (command not sent).
  bool createRun(
    String prompt, {
    String? runId,
    List<Map<String, dynamic>>? input,
    String? modelId,
  }) {
    return sendCommand(
      type: 'run.create',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {
        'input':
            input ??
            [
              {'type': 'text', 'text': prompt},
            ],
        'privacy_mode': 'allow_cloud',
        if (runId != null) 'run_id': runId,
        if (modelId != null) 'model_id': modelId,
      },
    );
  }

  void resolveApproval(String approvalId, String decision) {
    sendCommand(
      type: 'approval.resolve',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {'approval_id': approvalId, 'decision': decision},
    );
  }

  void dispose() {
    _reconnectTimer?.cancel();
    _socket?.close();
    _eventController.close();
    _connectionController.close();
  }
}
