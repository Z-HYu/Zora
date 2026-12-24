import 'dart:async';

import 'package:zora_flutter/agent_client/agent_transport.dart';
import 'package:zora_flutter/agent_client/models.dart';

class FakeAgentTransport implements AgentTransport {
  final _events = StreamController<ZoraEvent>.broadcast(sync: true);
  final _connections = StreamController<bool>.broadcast(sync: true);

  late final Stream<ZoraEvent> _eventStream = Stream.multi((controller) {
    eventListens++;
    final sub = _events.stream.listen(controller.addSync);
    controller.onCancel = () {
      eventCancels++;
      return sub.cancel();
    };
  }, isBroadcast: true);
  late final Stream<bool> _connectionStream = Stream.multi((controller) {
    connectionListens++;
    final sub = _connections.stream.listen(controller.addSync);
    controller.onCancel = () {
      connectionCancels++;
      return sub.cancel();
    };
  }, isBroadcast: true);

  int eventListens = 0;
  int eventCancels = 0;
  int connectionListens = 0;
  int connectionCancels = 0;
  int connectCalls = 0;
  bool failConnect = false;
  int disposeCalls = 0;
  final commands = <String>[];
  ZoraEvent? firstEvent;
  Map<String, Object?>? lastCreate;

  @override
  Stream<ZoraEvent> get events => _eventStream;
  @override
  Stream<bool> get connectionStatus => _connectionStream;
  @override
  bool isConnected = false;
  @override
  bool get supportsSkillManagement => true;
  @override
  String serverUrl = 'ws://fake';
  @override
  void connect({String? url}) {
    connectCalls++;
    if (failConnect) throw StateError('fake connect failure');
    serverUrl = url ?? serverUrl;
    isConnected = true;
    _connections.add(true);
    if (firstEvent case final event?) emit(event);
  }

  void emit(ZoraEvent event) => _events.add(event);

  @override
  void dispose() {
    if (disposeCalls++ != 0) return;
    isConnected = false;
    unawaited(_events.close());
    unawaited(_connections.close());
  }

  @override
  void fetchRuns() => commands.add('runs');
  @override
  void deleteRun(String runId) => commands.add('delete:$runId');
  @override
  void fetchPendingApprovals() => commands.add('approvals');
  @override
  void replayRun(String runId) => commands.add('replay:$runId');
  @override
  void fetchModels() => commands.add('models');
  @override
  void pauseRun(String runId) => commands.add('pause:$runId');
  @override
  void resumeRun(String runId) => commands.add('resume:$runId');
  @override
  void setRunModel(String runId, String modelId) =>
      commands.add('model:$runId:$modelId');
  @override
  Future<bool> createRun(
    String prompt, {
    String? runId,
    List<Map<String, dynamic>>? input,
    String? modelId,
    Map<String, dynamic>? skillSelection,
    String privacyMode = 'allow_cloud',
  }) async {
    commands.add('create:$prompt');
    lastCreate = {
      'prompt': prompt,
      'runId': runId,
      'input': input,
      'modelId': modelId,
      'skillSelection': skillSelection,
      'privacyMode': privacyMode,
    };
    return true;
  }

  @override
  void resolveApproval(String approvalId, String decision) =>
      commands.add('approval:$approvalId:$decision');
  @override
  void revealArtifact(String path) => commands.add('reveal:$path');
}
