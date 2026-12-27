import 'dart:async';
import 'dart:convert';

import 'package:uuid/uuid.dart';
import 'package:zora_web_host/zora_web_host.dart';

import '../agent_client/models.dart';
import 'plugin_repository.dart';

/// A single trusted instance. Page IDs only correlate RPCs. Workspace, task
/// identity, permissions and privacy are always supplied by native code.
class PluginBridge implements WebMessageBridge {
  PluginBridge({
    required this.workspaceId,
    required this.reply,
    required PluginRepository repository,
    required this.privacyMode,
  }) : _repository = repository {
    _events = repository.updates.listen(_onEvent);
    _connections = repository.connections.listen((connected) {
      if (connected || _closed) return;
      repository.disconnect();
      _fail('HOST_DISCONNECTED');
    });
  }

  final String workspaceId;
  final String Function() privacyMode;
  final WebReply reply;
  final PluginRepository _repository;
  late final StreamSubscription<ZoraEvent> _events;
  late final StreamSubscription<bool> _connections;
  Future<void> _delivery = Future.value();
  bool _closed = false;
  bool _ready = false;
  int _lastRequest = 0;
  String? _task;
  String? _starting;
  int _seq = 0;
  Timer? _timeout;

  void _post(PluginData value) {
    _delivery = _delivery
        .then<void>((_) async {
          if (!_closed) await reply({'version': 1, ...value});
        })
        .catchError((Object _) => dispose());
  }

  void _error(String id, String code) => _post({
    'request_id': id,
    'error': {'code': code},
  });

  void _result(String id, PluginData result) =>
      _post({'request_id': id, 'result': result});

  @override
  void receive(String message) {
    if (_closed || message.length > 80000) return;
    Object? raw;
    try {
      raw = jsonDecode(message);
    } on FormatException {
      return;
    }
    if (raw is! PluginData) return;
    final id = raw['request_id'];
    if (id is! String || !RegExp(r'^[1-9][0-9]{0,9}$').hasMatch(id)) return;
    final number = int.parse(id);
    if (number <= _lastRequest) return; // Replays cannot repeat a paid action.
    _lastRequest = number;
    if (raw['version'] != 1) return _error(id, 'API_INCOMPATIBLE');
    final params = raw['params'];
    if (raw.length != 4 || params is! PluginData) {
      return _error(id, 'INVALID_INPUT');
    }
    final method = raw['method'];
    if (method == 'hello' && params.isEmpty) {
      _ready = true;
      return _result(id, {
        'workspaceId': workspaceId,
        'pluginId': 'builtin.translation',
        'actions': ['translation.translate_selection'],
      });
    }
    if (!_ready) return _error(id, 'NOT_READY');
    if (method == 'agent.startTask') {
      if (_task != null) return _error(id, 'BUSY');
      final action = params['action_id'];
      if (action != 'translation.translate_selection') {
        return _error(id, 'CAPABILITY_DENIED');
      }
      final input = params['input'];
      if (params.length != 2 ||
          input is! PluginData ||
          input.length != 2 ||
          input['text'] is! String ||
          input['target_language'] is! String ||
          (input['text'] as String).trim().isEmpty ||
          (input['text'] as String).length > 12000) {
        return _error(id, 'INVALID_INPUT');
      }
      unawaited(_start(id, action as String, input));
    } else if (method == 'agent.cancel') {
      final task = _task;
      if (task == null || params.length != 1 || params['task_id'] != task) {
        return _error(id, 'TASK_NOT_FOUND');
      }
      unawaited(_cancel(id, task));
    } else {
      _error(id, 'ACTION_UNSUPPORTED');
    }
  }

  Future<void> _start(String id, String action, PluginData input) async {
    final task = _task = const Uuid().v4();
    _starting = id;
    _seq = 0;
    _timeout = Timer(const Duration(seconds: 135), () {
      _repository.abort(task);
      _fail('TIMEOUT');
    });
    try {
      await _repository.start(
        workspaceId: workspaceId,
        taskId: task,
        actionId: action,
        input: input,
        privacyMode: privacyMode(),
      );
      if (_task == task) _acknowledge(task);
    } catch (e) {
      if (_task != task) return;
      if (e is PluginError && e.code == 'TIMEOUT') _repository.abort(task);
      _fail(e is PluginError ? e.code : 'CAPABILITY_DENIED');
    }
  }

  Future<void> _cancel(String id, String task) async {
    try {
      await _repository.cancel(task);
      _result(id, {'cancelled': true});
    } catch (e) {
      _error(id, e is PluginError ? e.code : 'HOST_DISCONNECTED');
    }
  }

  void _acknowledge(String task) {
    final id = _starting;
    if (id == null) return;
    _starting = null;
    _result(id, {'taskId': task});
  }

  void _onEvent(ZoraEvent event) {
    final data = event.payload as PluginData;
    final task = _task;
    if (_closed ||
        task == null ||
        data['task_id'] != task ||
        event.seq <= _seq) {
      return;
    }
    if (event.seq != _seq + 1) {
      _repository.abort(task);
      return _fail('STREAM_INTERRUPTED');
    }
    final type = data['type'];
    if (!const {
      'agent.delta',
      'agent.completed',
      'agent.failed',
      'agent.cancelled',
    }.contains(type)) {
      return;
    }
    // A very fast backend can deliver the first delta before the RPC future
    // resumes. Always enqueue the task handle first.
    _acknowledge(task);
    _seq = event.seq;
    _post({
      'stream_id': task,
      'seq': _seq,
      'type': type,
      if (type == 'agent.delta' && data['text'] is String) 'text': data['text'],
      if (type == 'agent.failed' && data['code'] is String)
        'code': data['code'],
    });
    if (type != 'agent.delta') _reset();
  }

  void _fail(String code) {
    if (_task == null) return;
    if (_starting case final String id) {
      _error(id, code);
    } else {
      _post({
        'stream_id': _task,
        'seq': _seq + 1,
        'type': 'agent.failed',
        'code': code,
      });
    }
    _reset();
  }

  void _reset() {
    _timeout?.cancel();
    _task = null;
    _starting = null;
  }

  @override
  void dispose() {
    if (_closed) return;
    _closed = true;
    if (_task case final String task) _repository.abort(task);
    _reset();
    _events.cancel();
    _connections.cancel();
    _repository.dispose();
  }
}
