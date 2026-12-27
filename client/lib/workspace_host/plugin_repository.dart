import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../agent_client/agent_transport.dart';
import '../agent_client/models.dart';
import '../app/runtime_events.dart';
import '../sidecar/sidecar_paths.dart';

class PluginError implements Exception {
  const PluginError(this.code);
  final String code;
}

typedef PluginData = Map<String, dynamic>;

/// Only this native adapter knows the sidecar credential and WS commands.
class PluginRepository {
  PluginRepository({
    required AgentTransport client,
    RuntimeEvents? runtime,
    String? stateDirectory,
  }) : _client = client,
       _events = runtime?.events ?? client.events,
       connections = runtime?.connectionStatus ?? client.connectionStatus,
       _stateDirectory = stateDirectory ?? zoraStateDir();

  final AgentTransport _client;
  final Stream<ZoraEvent> _events;
  final String _stateDirectory;
  bool _disposed = false;
  int _generation = 0;
  String? _workspaceId;

  final Stream<bool> connections;
  Stream<ZoraEvent> get updates => _events.where(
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
    final key = await File(joinPath([_stateDirectory, 'plugin-host.key']))
        .readAsBytes();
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
    return !_disposed &&
        _client.sendPluginCommand(commandId: id, type: method, payload: params);
  }

  StreamSubscription<ZoraEvent>? _replies;
  final _waiting = <String, Completer<PluginData>>{};

  Future<PluginData> _request(
    String method,
    String id,
    PluginData params,
  ) async {
    if (_disposed) throw const PluginError('HOST_DISCONNECTED');
    final pending = _waiting[id] = Completer<PluginData>();
    _replies ??= _events.listen((event) {
      final data = event.payload;
      if (event.type == 'plugin.reply' &&
          !event.isReplay &&
          data is PluginData &&
          data['command_id'] is String) {
        final target = _waiting[data['command_id']];
        if (target != null && !target.isCompleted) target.complete(data);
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
    unawaited(_replies?.cancel());
    disconnect();
  }
}
