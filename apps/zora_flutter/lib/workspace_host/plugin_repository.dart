import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../agent_client/agent_client.dart';
import '../sidecar/sidecar_paths.dart';

class PluginError implements Exception {
  const PluginError(this.code);
  final String code;
}

typedef PluginData = Map<String, dynamic>;

/// Only this native adapter knows the sidecar credential and WS commands.
class PluginRepository {
  PluginRepository({AgentClient? client, String? stateDirectory})
    : _client = client ?? AgentClient(),
      _stateDirectory = stateDirectory ?? zoraStateDir();

  final AgentClient _client;
  final String _stateDirectory;
  bool _disposed = false;
  int _generation = 0;
  String? _workspaceId;

  Stream<bool> get connections => _client.connectionStatus;
  Stream<ZoraEvent> get updates => _client.events.where(
    (e) => e.type == 'plugin.stream' && !e.isReplay && e.payload is PluginData,
  );

  Future<void> start({
    required String workspaceId,
    required String taskId,
    required String actionId,
    required PluginData input,
    required String privacyMode,
  }) async {
    final generation = _generation;
    _workspaceId ??= workspaceId;
    if (_workspaceId != workspaceId) {
      throw const PluginError('CAPABILITY_DENIED');
    }
    final grant = await _request('plugin.open', const Uuid().v4(), {
      'plugin_id': 'builtin.translation',
      'version': 1,
      'workspace_id': workspaceId,
    });
    final session = grant['session_id'];
    if (session is! String) throw const PluginError('API_INCOMPATIBLE');
    final key = await File(
      joinPath([_stateDirectory, 'plugin-host.key']),
    ).readAsBytes();
    if (generation != _generation || _disposed) {
      throw const PluginError('HOST_DISCONNECTED');
    }
    if (key.length != 32) throw const PluginError('CAPABILITY_DENIED');
    // Authenticate the local gateway before sending the source text.
    String sign(String role) => Hmac(
      sha256,
      key,
    ).convert(utf8.encode('$role/$workspaceId/$session')).toString();
    if (grant['server_proof'] != sign('gateway')) {
      throw const PluginError('CAPABILITY_DENIED');
    }
    final proof = sign('builtin.translation');
    await _request('plugin.start', taskId, {
      'session_id': session,
      'proof': proof,
      'privacy_mode': privacyMode,
      'action_id': actionId,
      'input': input,
    });
  }

  bool _send(String method, String id, PluginData params) {
    final host = Uri.tryParse(_client.serverUrl)?.host;
    if (_disposed ||
        _client.isPaired ||
        !const {'127.0.0.1', 'localhost', '::1'}.contains(host)) {
      return false;
    }
    return _client.sendCommand(
      commandId: id,
      type: method,
      payload: params,
      actorId: _client.actorId,
      targetDeviceId: _client.targetDeviceId,
    );
  }

  final _waiting = <String, Completer<PluginData>>{};

  Future<PluginData> _request(
    String method,
    String id,
    PluginData params,
  ) async {
    final pending = _waiting[id] = Completer<PluginData>();
    final sub = _client.events.listen((event) {
      final data = event.payload;
      if (event.type == 'plugin.reply' &&
          !event.isReplay &&
          data is PluginData &&
          data['command_id'] == id &&
          !pending.isCompleted) {
        pending.complete(data);
      }
    });
    try {
      if (!_send(method, id, params)) {
        throw const PluginError('HOST_DISCONNECTED');
      }
      final result = await pending.future.timeout(
        const Duration(seconds: 5),
        onTimeout: () => throw const PluginError('TIMEOUT'),
      );
      if (result['code'] case final String code) throw PluginError(code);
      return result;
    } finally {
      _waiting.remove(id);
      await sub.cancel();
    }
  }

  Future<void> cancel(String id) async {
    await _request('plugin.cancel', const Uuid().v4(), {
      'task_id': id,
      'workspace_id': _workspaceId,
    });
  }

  void abort(String id) {
    _send('plugin.cancel', const Uuid().v4(), {
      'task_id': id,
      'workspace_id': _workspaceId,
    });
  }

  void disconnect() {
    _generation++;
    for (final pending in _waiting.values) {
      if (!pending.isCompleted) {
        pending.completeError(const PluginError('HOST_DISCONNECTED'));
      }
    }
  }

  void dispose() {
    _disposed = true;
    disconnect();
  }
}
