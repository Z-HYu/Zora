import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

class ZoraEvent {
  final String eventId;
  final String type;
  final String? runId;
  final String? threadId;
  final int seq;
  final int createdAt;
  final String source;
  final String scope;
  final dynamic payload;
  final bool isReplay;

  ZoraEvent({
    required this.eventId,
    required this.type,
    this.runId,
    this.threadId,
    required this.seq,
    required this.createdAt,
    required this.source,
    required this.scope,
    required this.payload,
    this.isReplay = false,
  });

  factory ZoraEvent.fromJson(Map<String, dynamic> json) {
    return ZoraEvent(
      eventId: json['event_id'] as String,
      type: json['type'] as String,
      runId: json['run_id'] as String?,
      threadId: json['thread_id'] as String?,
      seq: json['seq'] as int,
      createdAt: json['created_at'] as int,
      source: json['source'] as String,
      scope: json['scope'] as String,
      payload: json['payload'],
      isReplay: json['is_replay'] as bool? ?? false,
    );
  }
}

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

    // Auto reconnect in 3 seconds
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 3), () {
      if (kDebugMode) {
        print('Attempting to reconnect...');
      }
      _connect();
    });
  }

  void sendCommand({
    required String type,
    required String actorId,
    required String targetDeviceId,
    required Map<String, dynamic> payload,
  }) {
    if (!isConnected) {
      if (kDebugMode) {
        print('Cannot send command. Not connected.');
      }
      return;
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
  }

  void fetchRuns() {
    sendCommand(
      type: 'run.list',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {},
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

  void addModel(String name, String endpoint, String apiKey, String modelId) {
    sendCommand(
      type: 'model.add',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {
        'name': name,
        'endpoint': endpoint,
        'api_key': apiKey,
        'model_id': modelId,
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

  void createRun(String prompt, {String? runId, List<Map<String, dynamic>>? input}) {
    sendCommand(
      type: 'run.create',
      actorId: 'user_local',
      targetDeviceId: 'device_local',
      payload: {
        'input': input ?? [
          {'type': 'text', 'text': prompt},
        ],
        'privacy_mode': 'allow_cloud',
        if (runId != null) 'run_id': runId,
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
