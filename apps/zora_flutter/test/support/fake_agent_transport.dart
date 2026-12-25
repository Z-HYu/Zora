import 'dart:async';

import 'package:zora_flutter/agent_client/agent_transport.dart';
import 'package:zora_flutter/agent_client/models.dart';

class FakeAgentTransport implements AgentTransport {
  final _events = StreamController<ZoraEvent>.broadcast(sync: true);
  final _snapshots = StreamController<AgentConnection>.broadcast(sync: true);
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

  int snapshotListens = 0;
  int snapshotCancels = 0;
  bool deferHandshake = false;
  ConnectionPhase _phase = ConnectionPhase.disconnected;

  @override
  AgentConnection get connection => (url: serverUrl, phase: _phase);

  @override
  Stream<AgentConnection> get connectionChanges => Stream.multi((controller) {
    snapshotListens++;
    final sub = _snapshots.stream.listen(controller.addSync);
    controller.onCancel = () {
      snapshotCancels++;
      return sub.cancel();
    };
  }, isBroadcast: true);

  void transition(ConnectionPhase phase) {
    final wasOpen = isConnected;
    _phase = phase;
    _snapshots.add(connection);
    if (phase != ConnectionPhase.connecting || wasOpen) {
      _connections.add(isConnected);
    }
  }

  int eventListens = 0;
  int eventCancels = 0;
  int connectionListens = 0;
  int connectionCancels = 0;
  int connectCalls = 0;
  bool failConnect = false;
  int disposeCalls = 0;
  final commands = <String>[];
  ZoraEvent? firstEvent;
  FutureOr<bool> createRunResult = true;
  Map<String, Object?>? lastCreate;
  Map<String, Object?>? lastKillSwitch;
  Map<String, Object?>? lastAuditExport;
  Map<String, Object?>? lastModelTest;
  Map<String, Object?>? lastModelAdd;
  Map<String, Object?>? lastModelUpdate;

  @override
  Stream<ZoraEvent> get events => _eventStream;
  @override
  Stream<bool> get connectionStatus => _connectionStream;
  @override
  bool get isConnected => _phase == ConnectionPhase.connected;
  @override
  bool get supportsSkillManagement => true;
  @override
  String serverUrl = 'ws://fake';

  Object _identity = Object();
  @override
  Object get runScope => _identity;

  void changeRunScope() {
    _identity = Object();
    _connections.add(isConnected);
  }

  @override
  void connect({String? url}) {
    connectCalls++;
    if (failConnect) throw StateError('fake connect failure');
    final changed = url != null && url != serverUrl;
    if (changed) _identity = Object();
    serverUrl = url ?? serverUrl;
    final notifyScope = changed && !isConnected;
    transition(ConnectionPhase.connecting);
    if (notifyScope) _connections.add(false);
    if (deferHandshake) return;
    transition(ConnectionPhase.connected);
    if (firstEvent case final event?) emit(event);
  }

  void emit(ZoraEvent event) => _events.add(event);

  @override
  void dispose() {
    if (disposeCalls++ != 0) return;
    _phase = ConnectionPhase.disconnected;
    unawaited(_snapshots.close());
    unawaited(_events.close());
    unawaited(_connections.close());
  }

  String? lastThreadsCommandId;

  @override
  void fetchThreads({String? commandId}) {
    lastThreadsCommandId = commandId;
    commands.add('threads');
  }

  @override
  void createThread(String threadId, {String? title}) =>
      commands.add('thread.create:$threadId:$title');
  @override
  void renameThread(String threadId, String title) =>
      commands.add('thread.rename:$threadId:$title');
  @override
  void deleteThread(String threadId) => commands.add('delete:$threadId');
  String? lastMessagesCommandId;
  final messageCommandIds = <String, String?>{};

  @override
  void fetchThreadMessages(
    String threadId, {
    String? beforeId,
    String? commandId,
  }) {
    lastMessagesCommandId = commandId;
    messageCommandIds[threadId] = commandId;
    commands.add('messages:$threadId:$beforeId');
  }

  @override
  void fetchRuns(String threadId) => commands.add('runs:$threadId');
  @override
  void fetchPendingApprovals() => commands.add('approvals');
  String? lastReplayCommandId;
  @override
  void replayRun(
    String runId, {
    required String commandId,
    required int fromSeq,
    int? throughSeq,
  }) {
    lastReplayCommandId = commandId;
    commands.add('replay:$runId:$fromSeq:$throughSeq');
  }

  @override
  void cancelRun(String runId) => commands.add('cancel:$runId');
  @override
  void fetchModels() => commands.add('models');
  @override
  void fetchSecurityStatus() => commands.add('security');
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
    required String runId,
    required String threadId,
    List<Map<String, dynamic>>? input,
    String? modelId,
    Map<String, dynamic>? skillSelection,
    String privacyMode = 'allow_cloud',
  }) async {
    commands.add('create:$prompt');
    lastCreate = {
      'prompt': prompt,
      'runId': runId,
      'threadId': threadId,
      'input': input,
      'modelId': modelId,
      'skillSelection': skillSelection,
      'privacyMode': privacyMode,
    };
    return createRunResult;
  }

  @override
  void resolveApproval(
    String approvalId,
    String decision, {
    required String runId,
    required String toolCallId,
  }) => commands.add('approval:$runId:$toolCallId:$approvalId:$decision');
  @override
  void revealArtifact(String path) => commands.add('reveal:$path');

  @override
  void setKillSwitch(bool engaged, {String? reason}) {
    commands.add('kill:$engaged');
    lastKillSwitch = {'engaged': engaged, 'reason': reason};
  }

  @override
  void exportAudit({int? since, int? until, int? limit}) {
    commands.add('audit');
    lastAuditExport = {'since': since, 'until': until, 'limit': limit};
  }

  @override
  void testModel({
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
    String? provider,
    String purpose = 'chat',
    bool generateSample = false,
    String? existingId,
  }) {
    commands.add('model.test:$modelId');
    lastModelTest = {
      'name': name,
      'endpoint': endpoint,
      'apiKey': apiKey,
      'modelId': modelId,
      'provider': provider,
      'purpose': purpose,
      'generateSample': generateSample,
      'existingId': existingId,
    };
  }

  @override
  void addModel({
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
    required String probeId,
    String? provider,
    String purpose = 'chat',
    Map<String, dynamic>? capability,
  }) {
    commands.add('model.add:$modelId');
    lastModelAdd = {
      'name': name,
      'endpoint': endpoint,
      'apiKey': apiKey,
      'modelId': modelId,
      'probeId': probeId,
      'provider': provider,
      'purpose': purpose,
      'capability': capability,
    };
  }

  @override
  void updateModel({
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
    commands.add('model.update:$id');
    lastModelUpdate = {
      'id': id,
      'name': name,
      'endpoint': endpoint,
      'apiKey': apiKey,
      'modelId': modelId,
      'probeId': probeId,
      'provider': provider,
      'purpose': purpose,
      'capability': capability,
    };
  }

  @override
  void activateModel(String id) => commands.add('model.activate:$id');

  @override
  void deleteModel(String id) => commands.add('model.delete:$id');
}
