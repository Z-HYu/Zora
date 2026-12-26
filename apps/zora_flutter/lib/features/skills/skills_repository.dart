import 'dart:async';

import 'package:uuid/uuid.dart';

import '../../agent_client/agent_transport.dart';
import '../../agent_client/event_reducer.dart';
import '../../agent_client/models.dart';
import 'skill_models.dart';

/// Application-owned gateway for Skill queries and mutations. It borrows the
/// shared Runtime streams. Consumers never open a socket or listen per request.
abstract interface class SkillsRepository {
  /// Current Runtime identity. Never reuse summaries across identities.
  Object get scope;

  /// Local presentation capability. The Runtime authorizes each mutation.
  bool get local;

  /// Whether requests can currently be dispatched.
  bool get connected;

  /// Broadcast invalidations for connection, identity and catalogue changes.
  /// Read [scope] and [connected] before requesting a fresh list.
  Stream<void> get changes;

  /// Awaits the correlated reply. Dispatch failure, timeout and disconnection
  /// fail the request. A timeout does not establish that a write was rejected.
  Future<SkillData> request(String type, [SkillData payload = const {}]);
}

/// Multiplexes replies by command ID, including simultaneous detail reads.
/// The provider disposes this gateway before releasing the Runtime streams.
final class RuntimeSkillsRepository implements SkillsRepository {
  RuntimeSkillsRepository(
    this._client,
    Stream<ZoraEvent> events,
    Stream<bool> connections,
  ) : _scope = _client.runScope {
    _events = events.listen(_receive);
    _connections = connections.listen((open) {
      if (!open || _scope != scope) {
        _scope = scope;
        _cancelPending();
      }
      _changes.add(null);
    });
  }

  final AgentTransport _client;
  Object _scope;
  final _pending =
      <String, ({String type, Completer<SkillData> reply, Timer timer})>{};
  final _changes = StreamController<void>.broadcast(sync: true);
  late final StreamSubscription<ZoraEvent> _events;
  late final StreamSubscription<bool> _connections;

  @override
  Stream<void> get changes => _changes.stream;
  @override
  bool get local => _client.supportsSkillManagement;
  @override
  Object get scope => _client.runScope;
  @override
  bool get connected => _client.isConnected;

  @override
  Future<SkillData> request(String type, [SkillData payload = const {}]) {
    if (_changes.isClosed || !connected || scope != _scope) {
      return Future.error(StateError('未连接到 Agent，请重试'));
    }
    if (!type.startsWith('skill.') || (type != 'skill.list' && !local)) {
      return Future.error(StateError('请在运行 Agent 的桌面端管理技能。'));
    }
    final id = const Uuid().v4();
    final reply = Completer<SkillData>();
    final timer = Timer(const Duration(seconds: 10), () {
      _pending.remove(id)?.reply.completeError(StateError('请求超时，请刷新确认'));
    });
    _pending[id] = (type: type, reply: reply, timer: timer);
    try {
      if (!_client.sendSkillCommand(
        commandId: id,
        type: type,
        payload: payload,
      )) {
        throw StateError('未连接到 Agent，请重试');
      }
    } catch (error, stack) {
      timer.cancel();
      _pending.remove(id)?.reply.completeError(error, stack);
    }
    return reply.future;
  }

  void _receive(ZoraEvent event) {
    if (event.seq != 0 || event.isReplay || _scope != scope) return;
    final rejected = event.type == 'device.command_rejected';
    final data = rejected && event.payload is Map
        ? Map<String, dynamic>.from(event.payload as Map)
        : const EventReducer().skillReply(event);
    if (data == null) return;
    if (event.type == 'skill.changed') {
      _changes.add(null);
      return;
    }
    final id = data['command_id'];
    final request = _pending[id];
    if (request == null) return;
    final error = rejected || event.type.endsWith('error');
    final expected = request.type == 'skill.list'
        ? 'skill.list_response'
        : 'skill.response';
    if (!error && event.type != expected) return;
    _pending.remove(id);
    request.timer.cancel();
    if (error) {
      request.reply.completeError(
        StateError(data['message']?.toString() ?? '操作失败'),
      );
    } else {
      request.reply.complete(data);
    }
  }

  void _cancelPending() {
    for (final request in _pending.values) {
      request.timer.cancel();
      request.reply.completeError(StateError('连接已断开'));
    }
    _pending.clear();
  }

  /// Retires all requests without disposing the application-owned transport.
  void dispose() {
    _events.cancel();
    _connections.cancel();
    _changes.close();
    _cancelPending();
  }
}
