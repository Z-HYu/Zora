import 'dart:async';
import '../../agent_client/agent_client.dart';
import 'skill_models.dart';

class SkillsRepository {
  final _client = AgentClient();
  static const _reducer = EventReducer();
  static int _counter = 0;
  bool get local => _client.supportsSkillManagement;
  Stream<List<dynamic>> get skillsStream => _client.events
      .where((event) => event.type == 'skill.list_response')
      .map((event) => _reducer.skillReply(event)?['skills'] as List? ?? []);
  Stream<void> get changes => _client.events
      .where((e) => e.type == 'skill.changed' && _reducer.skillReply(e) != null)
      .map((_) {});
  Stream<bool> get connections => _client.connectionStatus;

  void fetchSkills() => _client.fetchSkills();

  Future<SkillData> request(String type, [SkillData payload = const {}]) async {
    final id = 'skill_${DateTime.now().microsecondsSinceEpoch}_${_counter++}';
    final completer = Completer<SkillData>();
    final sub = _client.events.listen((event) {
      final reply = _reducer.skillReply(event);
      if (reply == null || reply['command_id'] != id || completer.isCompleted) {
        return;
      }
      if (event.type.endsWith('error')) {
        completer.completeError(
          StateError(reply['message']?.toString() ?? '操作失败'),
        );
      } else {
        completer.complete(reply);
      }
    });
    try {
      if (!_client.sendCommand(
        commandId: id,
        type: type,
        actorId: _client.actorId,
        targetDeviceId: _client.targetDeviceId,
        payload: payload,
      )) {
        throw StateError('未连接到 Agent，请重试');
      }
      return await completer.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () => throw StateError('请求超时，请刷新确认'),
      );
    } finally {
      await sub.cancel();
    }
  }
}
