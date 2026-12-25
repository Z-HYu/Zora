/// The app-owned writer for thread history, run streams and approvals.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../agent_client/agent_client.dart';
import 'run_repository.dart';
import 'thread_timeline.dart';
import 'widgets/timeline_builder.dart';

/// Keeps selection independent of execution. Each send starts a new run.
///
/// Owned by the root container through RunBinding, started before
/// connection, and disposed with the application. Widgets borrow it and
/// subscribe to Listenable notifications. A non-empty timeline does not prove
/// complete Replay, and optimistic events are not confirmed Runtime state.
class RunViewModel extends ChangeNotifier {
  RunViewModel({
    required RunRepository repository,
    EventReducer reducer = const EventReducer(),
  }) : _repository = repository,
       _reducer = reducer;

  final RunRepository _repository;
  final EventReducer _reducer;

  StreamSubscription<ZoraEvent>? _eventSub;
  StreamSubscription<bool>? _connSub;

  WorkspaceEventState _workspace = const WorkspaceEventState();
  final _timelines = <String, ThreadTimeline>{};
  final _replays = <String, ({String threadId, String commandId})>{};
  final _creating = <String, String>{};
  List<Map<String, dynamic>> _runRows = const [];
  static const _uuid = Uuid();
  List<Map<String, dynamic>> _models = const [];
  String? _selectedThreadId;
  String? _draftModelId;
  bool _started = false;
  bool _disposed = false;
  bool _notifyScheduled = false;

  List<Map<String, dynamic>> get threads => _workspace.threads;
  List<Map<String, dynamic>> get approvals => _workspace.approvals;
  List<Map<String, dynamic>> get models => List.unmodifiable(
    _models.where((m) => (m['purpose']?.toString() ?? 'chat') == 'chat'),
  );
  List<Map<String, dynamic>> get imageModels => List.unmodifiable(
    _models.where((m) => m['purpose']?.toString() == 'image_generation'),
  );
  bool get hasActiveImageModel =>
      imageModels.any((m) => m['isActive'] == 1 || m['isActive'] == true);
  bool get supportsSkillSelection => _repository.supportsSkillSelection;
  String? get selectedThreadId => _selectedThreadId;

  Map<String, dynamic>? _thread(String? id) =>
      threads.where((row) => row['id'] == id).firstOrNull;

  String? _activeFor(String? id) =>
      _creating[id] ?? _thread(id)?['active_run_id'] as String?;

  /// Only this run can receive execution controls for the selected thread.
  String? get activeRunId => _activeFor(selectedThreadId);

  /// A new chat needs a connection. An existing thread also needs its history
  /// and any outstanding replay to finish before another turn can start.
  bool get canSend {
    if (!_repository.isConnected) return false;
    final threadId = selectedThreadId;
    if (threadId == null) return true;
    final timeline = _timelines[threadId];
    return timeline != null &&
        timeline.pageState == HistoryPageState.loaded &&
        timeline.failedReplays.isEmpty &&
        _activeFor(threadId) == null &&
        !_replays.values.any((request) => request.threadId == threadId);
  }

  ThreadTimeline _timeline(String id) =>
      _timelines.putIfAbsent(id, () => ThreadTimeline(_reducer));

  RunTimelineState timelineFor(String threadId) {
    final timeline = _timelines[threadId];
    if (timeline == null) return const RunTimelineState();
    final thread = _thread(threadId);
    return timeline.stateFor(
      activeRunId: _creating[threadId] ?? thread?['active_run_id'] as String?,
      latestRunId: thread?['latest_run_id'] as String?,
      status: thread?['status'] as String?,
    );
  }

  /// Defer [notifyListeners] so callers (e.g. [RunTimeline.initState]) never
  /// trigger parent [setState] during an active build.
  void _notifyLater() {
    if (_disposed || _notifyScheduled) return;
    _notifyScheduled = true;
    scheduleMicrotask(() {
      _notifyScheduled = false;
      if (_disposed) return;
      notifyListeners();
    });
  }

  /// Subscribe once before connect. Reconnection resumes from each known
  /// active run's first missing event, without re-executing user input.
  void start() {
    if (_started) return;
    _started = true;
    _eventSub = _repository.events.listen(_onEvent);
    _connSub = _repository.connectionStatus.listen((connected) {
      if (connected) {
        _sync();
        return;
      }
      for (final timeline in _timelines.values) {
        if (timeline.pageState == HistoryPageState.loading) {
          timeline.pageState = HistoryPageState.failed;
        }
      }
      for (final entry in _replays.entries) {
        final threadId = entry.value.threadId;
        if (_activeFor(threadId) != entry.key) {
          _timeline(threadId).failedReplays.add(entry.key);
        }
      }
      _replays.clear();
      _notifyLater();
    });
    if (_repository.isConnected) _sync();
  }

  void _sync() {
    _repository.fetchThreads();
    _repository.fetchPendingApprovals();
    _repository.fetchModels();
    for (final threadId in _timelines.keys) {
      final runId = _activeFor(threadId);
      if (runId != null) _replay(threadId, runId);
    }
    _notifyLater();
  }

  void _onEvent(ZoraEvent event) {
    if (event.seq > 0 && event.threadId != null && event.runId != null) {
      _receiveRunEvent(event);
      return;
    }
    if (event.isReplay || event.payload is! Map) return;
    final payload = event.payload as Map;
    final threadId = payload['thread_id'] as String? ?? event.threadId;
    final runId = payload['run_id'] as String? ?? event.runId;
    if (event.type == 'events.replay_response') {
      if (runId != null) _nextPage(runId, payload);
      return;
    }

    final workspace = _reducer.reduceWorkspace(_workspace, event);
    if (workspace != null) _workspace = workspace;
    switch (event.type) {
      case 'model.list_response':
        final entries = payload['models'];
        if (entries is! List) return;
        _models = entries
            .whereType<Map>()
            .map(Map<String, dynamic>.from)
            .toList(growable: false);
      case 'thread.created':
      case 'thread.renamed':
        _repository.fetchThreads();
      case 'thread.deleted':
      case 'thread.history_removed':
        final removed = _reducer.removedThreadIds(event);
        _timelines.removeWhere((id, _) => removed.contains(id));
        _creating.removeWhere((id, _) => removed.contains(id));
        _replays.removeWhere(
          (id, request) => removed.contains(request.threadId),
        );
        if (removed.contains(selectedThreadId)) selectThread(null);
      case 'thread.messages_response':
        if (threadId == null ||
            _timelines[threadId]?.pageState != HistoryPageState.loading) {
          return;
        }
        _timeline(threadId).addPage(threadId, payload);
      case 'run.list_response':
        final runs = payload['runs'];
        if (threadId != selectedThreadId || runs is! List) return;
        _runRows = runs
            .whereType<Map>()
            .map(Map<String, dynamic>.from)
            .toList();
      case 'thread.list_response':
        _replayUnseenRun();
      case 'device.command_rejected':
      case 'error':
        if (payload['command_type'] == 'thread.messages') {
          final timeline = _timelines[threadId];
          if (timeline?.pageState == HistoryPageState.loading) {
            timeline!.pageState = HistoryPageState.failed;
            _notifyLater();
          }
          return;
        }
        if (threadId == null ||
            runId == null ||
            _creating[threadId] != runId ||
            !const {
              'run.create',
              'device.command',
            }.contains(payload['command_type'])) {
          return;
        }
        _reject(
          threadId,
          runId,
          (payload['message'] ?? payload['error'])?.toString() ?? '执行请求失败',
        );
        _repository.fetchThreads();
      default:
        if (workspace == null) return;
    }
    _notifyLater();
  }

  void _receiveRunEvent(ZoraEvent event) {
    final runId = event.runId!;
    final threadId = event.threadId!;
    if (event.isReplay &&
        (event.commandId == null ||
            _replays[runId]?.commandId != event.commandId)) {
      return;
    }
    final timeline = _timeline(threadId);
    for (final accepted in timeline.accept(event)) {
      if (accepted.type == 'run.started') {
        if (_creating[threadId] == runId) _creating.remove(threadId);
        if (!accepted.isReplay) {
          if (_selectedThreadId == null) selectThread(threadId);
          _repository.fetchThreads();
        }
      }
      if (accepted.type.startsWith('run.')) {
        final run = timeline.run(runId)!;
        // Replay may unblock old live events after a newer turn has started.
        final latestSeq = _thread(threadId)?['latest_run_seq'] as int?;
        final current = _activeFor(threadId);
        if (current == runId ||
            (!accepted.isReplay &&
                !_creating.containsKey(threadId) &&
                (latestSeq == null || accepted.runSeq! > latestSeq))) {
          _patchThread(threadId, {
            'active_run_id': run.isTerminal ? null : runId,
            'latest_run_id': runId,
            'latest_run_seq': accepted.runSeq,
            'status': run.runStatus,
            'updated_at': accepted.createdAt,
            if (accepted.type == 'run.model_changed')
              'model_id': accepted.payload['model_id'],
          });
        }
      }
      if (!accepted.isReplay && accepted.type.startsWith('approval.')) {
        _repository.fetchPendingApprovals();
      }
      _notifyLater();
    }
    if (timeline.hasGap(runId)) _replay(threadId, runId);
  }

  void _patchThread(String threadId, Map<String, dynamic> changes) {
    _workspace = _workspace.copyWith(
      threads: [
        {...?_thread(threadId), 'id': threadId, ...changes},
        for (final row in _workspace.threads)
          if (row['id'] != threadId) row,
      ],
    );
  }

  void _replay(String threadId, String runId, {int? fromSeq, int? throughSeq}) {
    if (!_repository.isConnected) return;
    final timeline = _timeline(threadId);
    if (_replays.containsKey(runId) || timeline.failedReplays.contains(runId)) {
      return;
    }
    final commandId = _uuid.v4();
    _replays[runId] = (threadId: threadId, commandId: commandId);
    _notifyLater();
    _repository.replayRun(
      runId,
      commandId: commandId,
      fromSeq: fromSeq ?? timeline.nextSeq(runId),
      throughSeq: throughSeq,
    );
  }

  void _replayUnseenRun() {
    final selected = selectedThreadId;
    final active = activeRunId;
    if (selected != null &&
        active != null &&
        !_creating.containsKey(selected) &&
        _timeline(selected).nextSeq(active) == 1) {
      _replay(selected, active);
    }
  }

  void _nextPage(String runId, Map receipt) {
    final request = _replays[runId];
    if (request == null || receipt['command_id'] != request.commandId) return;
    _replays.remove(runId);
    _notifyLater();
    final threadId = request.threadId;
    final timeline = _timeline(threadId);
    if (receipt['ok'] != true) {
      if (receipt['error']?['code'] == 'RUN_NOT_FOUND' &&
          _creating[threadId] == runId) {
        _reject(threadId, runId, '运行未创建，请重新发送。');
      } else {
        timeline.failedReplays.add(runId);
      }
      return;
    }
    if (receipt['has_more'] == true) {
      _replay(
        threadId,
        runId,
        fromSeq: receipt['next_from_seq'] as int,
        throughSeq: receipt['through_seq'] as int,
      );
    } else if (timeline.hasGap(runId)) {
      timeline.failedReplays.add(runId);
    }
  }

  /// Select conversation history, independently of any in-flight execution.
  void selectThread(String? threadId) {
    if (_selectedThreadId == threadId) return;
    _selectedThreadId = threadId;
    _runRows = const [];
    _draftModelId = null;
    if (threadId != null) {
      final timeline = _timeline(threadId);
      if (timeline.pageState == HistoryPageState.initial) {
        _loadPage(threadId, timeline);
      }
      _replayUnseenRun();
    }
    _notifyLater();
  }

  void _loadPage(String threadId, ThreadTimeline timeline) {
    if (!_repository.isConnected) {
      timeline.pageState = HistoryPageState.failed;
      return;
    }
    timeline.pageState = HistoryPageState.loading;
    _repository.fetchThreadMessages(threadId, beforeId: timeline.beforeId);
  }

  /// Failed reads stay idle across renders and unrelated live events.
  bool canRetrySync(String threadId) {
    final timeline = _timelines[threadId];
    return _repository.isConnected &&
        timeline != null &&
        (timeline.pageState == HistoryPageState.failed ||
            timeline.failedReplays.isNotEmpty);
  }

  /// Retry only failed reads, without resubmitting any user input.
  void retrySync(String threadId) {
    if (!canRetrySync(threadId)) return;
    final timeline = _timeline(threadId);
    if (timeline.pageState == HistoryPageState.failed) {
      _loadPage(threadId, timeline);
    }
    for (final runId in timeline.failedReplays.toList()) {
      timeline.failedReplays.remove(runId);
      _replay(threadId, runId);
    }
    _notifyLater();
  }

  bool hasOlderMessages(String threadId) =>
      _timelines[threadId]?.beforeId != null;

  void loadOlderMessages(String threadId) {
    final timeline = _timelines[threadId];
    if (timeline == null ||
        timeline.pageState != HistoryPageState.loaded ||
        timeline.beforeId == null) {
      return;
    }
    _loadPage(threadId, timeline);
    _notifyLater();
  }

  /// Retain the local timeline until the Runtime confirms deletion.
  void deleteThread(String threadId) => _repository.deleteThread(threadId);

  void renameThread(String threadId, String title) {
    if (title.trim().isNotEmpty) {
      _repository.renameThread(threadId, title.trim());
    }
  }

  void cancelRun(String runId) => _repository.cancelRun(runId);

  void pauseRun(String runId) {
    _repository.pauseRun(runId);
  }

  void resumeRun(String runId) {
    _repository.resumeRun(runId);
  }

  void setRunModel(String runId, String modelId) {
    _repository.setRunModel(runId, modelId);
  }

  void revealArtifact(String path) {
    _repository.revealArtifact(path);
  }

  String? get composerModelId {
    if (_draftModelId != null &&
        models.any((model) => model['id'] == _draftModelId)) {
      return _draftModelId;
    }
    final pinned = _thread(selectedThreadId)?['model_id'] as String?;
    if (pinned != null && pinned.isNotEmpty) return pinned;
    for (final model in models) {
      if (model['isActive'] == 1 || model['isActive'] == true) {
        return model['id'] as String?;
      }
    }
    return null;
  }

  void selectComposerModel(String modelId) {
    final active = activeRunId;
    if (active != null) {
      setRunModel(active, modelId);
    } else {
      _draftModelId = modelId;
      _notifyLater();
    }
  }

  List<Map<String, dynamic>> _extractAttachmentsFromInput(
    List<Map<String, dynamic>>? input,
  ) {
    if (input == null || input.isEmpty) return const [];
    final attachments = <Map<String, dynamic>>[];
    for (final part in input) {
      final type = part['type']?.toString();
      if (type != 'image' && type != 'file') continue;
      final path = part['path']?.toString();
      final uri = part['uri']?.toString();
      final mime = part['mime']?.toString();
      final rawName = part['name']?.toString();
      final fallbackName = (path ?? uri ?? type ?? 'file').split('/').last;
      final name = (rawName != null && rawName.trim().isNotEmpty)
          ? rawName.trim()
          : fallbackName;
      final isImage =
          type == 'image' || (mime != null && mime.startsWith('image/'));
      attachments.add({
        'kind': isImage ? 'image' : 'file',
        'name': name,
        if (path != null && path.isNotEmpty) 'path': path,
        if (uri != null && uri.isNotEmpty) 'uri': uri,
        if (mime != null && mime.isNotEmpty) 'mime': mime,
        if (part['size'] is num) 'size': part['size'],
      });
    }
    return attachments;
  }

  bool canRetryTurn(String threadId, TimelineUserMessage message) {
    if (threadId != selectedThreadId || !canSend) return false;
    final timeline = timelineFor(threadId);
    return timeline.isTerminal &&
        timeline.pendingApprovals.isEmpty &&
        !message.isRemote &&
        message.attachments.every((file) => file.path?.isNotEmpty == true);
  }

  void retryTurn(String threadId, TimelineUserMessage message) {
    // Recheck synchronously: a second click can precede the optimistic rebuild.
    if (!canRetryTurn(threadId, message)) return;
    final input = <Map<String, dynamic>>[
      {
        'type': 'text',
        'text': message.text,
        if (message.directImage) 'intent': 'image.generate',
      },
      for (final file in message.attachments)
        {
          'type': file.isImage ? 'image' : 'file',
          'name': file.name,
          'path': ?file.path,
          'uri': ?file.uri,
          'mime': ?file.mime,
          'size': ?file.size,
        },
    ];
    createSkillRun(
      message.text,
      threadId: threadId,
      input: input,
      skillSelection: message.skillSelection,
      privacyMode: message.privacyMode,
    );
  }

  void createRun(
    String prompt, {
    String? threadId,
    List<Map<String, dynamic>>? input,
  }) => createSkillRun(prompt, threadId: threadId, input: input);

  /// Reserve the active slot synchronously, so repeated clicks cannot create
  /// concurrent runs. Only the thread ID survives across turns.
  void createSkillRun(
    String prompt, {
    String? threadId,
    List<Map<String, dynamic>>? input,
    Map<String, dynamic>? skillSelection,
    String privacyMode = 'allow_cloud',
  }) {
    if (!canSend || (threadId != null && threadId != selectedThreadId)) return;
    final isNew = selectedThreadId == null;
    final id = selectedThreadId ?? _uuid.v4();
    final runId = _uuid.v4();
    final now = DateTime.now().millisecondsSinceEpoch;
    final text = prompt.trim().isEmpty ? '（空消息）' : prompt;
    final modelId = composerModelId;
    _draftModelId = null;
    _selectedThreadId = id;
    _runRows = const [];
    _creating[id] = runId;
    final timeline = _timeline(id);
    final existing = _thread(id);
    if (isNew) timeline.pageState = HistoryPageState.loaded;
    _patchThread(id, {
      if (existing == null) ...{'title': text, 'created_at': now},
      'active_run_id': runId,
      'latest_run_id': runId,
      'status': 'running',
      'updated_at': now,
      'model_id': ?modelId,
    });
    final attachments = _extractAttachmentsFromInput(input);
    timeline.addLocal(
      ZoraEvent(
        eventId: _uuid.v4(),
        threadId: id,
        runId: runId,
        seq: 0,
        createdAt: now,
        source: 'user',
        scope: 'local',
        type: 'message.completed',
        payload: {
          'message_id': _uuid.v4(),
          'role': 'user',
          'delta': text,
          'optimistic': true,
          'privacy_mode': privacyMode,
          'skill_selection': ?skillSelection,
          if (attachments.isNotEmpty) 'attachments': attachments,
          if (input?.any((part) => part['intent'] == 'image.generate') == true)
            'direct_image': true,
        },
      ),
    );
    _notifyLater();
    unawaited(
      _dispatchCreateRun(
        id,
        runId,
        text,
        input,
        skillSelection,
        privacyMode,
        modelId,
      ),
    );
  }

  Future<void> _dispatchCreateRun(
    String threadId,
    String runId,
    String text,
    List<Map<String, dynamic>>? input,
    Map<String, dynamic>? skillSelection,
    String privacyMode,
    String? modelId,
  ) async {
    try {
      final sent = await _repository.createRun(
        text,
        threadId: threadId,
        runId: runId,
        input: input,
        skillSelection: skillSelection,
        privacyMode: privacyMode,
        modelId: modelId,
      );
      if (!sent) {
        _reject(
          threadId,
          runId,
          '未连接到 Agent Runtime（${_repository.agentUrl}）。',
        );
      }
    } catch (_) {
      _reject(threadId, runId, '发送失败，请检查连接。');
    }
  }

  void _reject(String threadId, String runId, String error) {
    if (_disposed || _creating[threadId] != runId) return;
    _creating.remove(threadId);
    _patchThread(threadId, {'active_run_id': null, 'status': 'failed'});
    _timeline(threadId).addLocal(
      ZoraEvent(
        eventId: _uuid.v4(),
        type: 'run.failed',
        runId: runId,
        threadId: threadId,
        seq: 0,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        source: 'system',
        scope: 'local',
        payload: {'status': 'failed', 'error': error},
      ),
    );
    _notifyLater();
  }

  /// Bind approvals to the original execution even when another thread is open.
  void resolveApproval(String approvalId, String decision) {
    final row = approvals.where((item) => item['id'] == approvalId).firstOrNull;
    final threadId = selectedThreadId;
    final event = threadId == null
        ? null
        : timelineFor(threadId).pendingApprovals[approvalId];
    final runId = event?.runId ?? row?['run_id'];
    final toolId = event?.payload['tool_call_id'] ?? row?['tool_call_id'];
    if (runId is String && toolId is String) {
      _repository.resolveApproval(
        approvalId,
        decision,
        runId: runId,
        toolCallId: toolId,
      );
    }
  }

  String formatTimeLabel(int? timestamp) {
    if (timestamp == null) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(timestamp);
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inSeconds < 10) return '1秒前';
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
    if (diff.inHours < 24) return '${diff.inHours}小时前';
    return '${dt.month}-${dt.day}';
  }

  /// Only fetch execution records when the user opens the inspector.
  void loadRunRecords() {
    final threadId = selectedThreadId;
    if (threadId != null) _repository.fetchRuns(threadId);
  }

  /// Snapshot for the session debug panel (current selection + workspace).
  Map<String, dynamic> debugSnapshot({String? threadId}) {
    final id = threadId ?? _selectedThreadId;
    final threadRow = _thread(id);
    final timeline = id != null ? timelineFor(id) : const RunTimelineState();
    final items = id != null ? buildTimelineItems(timeline) : <TimelineItem>[];

    final typeHistogram = <String, int>{};
    for (final e in timeline.events) {
      typeHistogram[e.type] = (typeHistogram[e.type] ?? 0) + 1;
    }

    return {
      'captured_at': DateTime.now().toIso8601String(),
      'connection': {
        'is_connected': _repository.isConnected,
        // Preserve the debug schema, but respect the injected transport.
        'agent_client_connected': _repository.isConnected,
      },
      'workspace': {
        'selected_thread_id': _selectedThreadId,
        'active_run_id': activeRunId,
        'threads_count': _workspace.threads.length,
        'approvals_count': _workspace.approvals.length,
        'threads': _workspace.threads,
        'approvals': _workspace.approvals,
        'cached_timeline_thread_ids': _timelines.keys.toList(),
      },
      'selected_thread': {
        'thread_id': id,
        'thread_row': threadRow,
        'runs': id == selectedThreadId ? _runRows : const [],
        'title': threadRow?['title'],
        'status': threadRow?['status'],
      },
      'timeline_state': {
        'event_count': timeline.events.length,
        'message_ids': timeline.messages.keys.toList(),
        'messages': timeline.messages,
        'pending_approval_ids': timeline.pendingApprovals.keys.toList(),
        'is_terminal': timeline.isTerminal,
        'seen_event_ids_count': timeline.seenEventIds.length,
        'event_type_histogram': typeHistogram,
      },
      'events': timeline.events.map((e) => e.toJson()).toList(),
      'timeline_items': items.map(_timelineItemDebug).toList(),
    };
  }

  Map<String, dynamic> _timelineItemDebug(TimelineItem item) {
    return switch (item) {
      TimelineUserMessage(:final messageId, :final text, :final createdAt) => {
        'kind': 'user_message',
        'message_id': messageId,
        'text': text,
        'created_at': createdAt,
      },
      TimelineAssistantMessage(
        :final messageId,
        :final text,
        :final createdAt,
        :final streaming,
      ) =>
        {
          'kind': 'assistant_message',
          'message_id': messageId,
          'text': text,
          'created_at': createdAt,
          'streaming': streaming,
        },
      TimelineMetaStarted(:final createdAt, :final live) => {
        'kind': 'meta_started',
        'created_at': createdAt,
        'live': live,
      },
      TimelineMetaCompleted(
        :final createdAt,
        :final durationMs,
        :final toolCount,
      ) =>
        {
          'kind': 'meta_completed',
          'created_at': createdAt,
          'duration_ms': durationMs,
          'tool_count': toolCount,
        },
      TimelineMetaCancelled(:final createdAt) => {
        'kind': 'meta_cancelled',
        'created_at': createdAt,
      },
      TimelineRunPaused(:final createdAt) => {
        'kind': 'run_paused',
        'created_at': createdAt,
      },
      TimelineModelChanged(:final modelId, :final createdAt) => {
        'kind': 'model_changed',
        'model_id': modelId,
        'created_at': createdAt,
      },
      TimelineStepPill(:final stepName, :final summary, :final createdAt) => {
        'kind': 'step_pill',
        'step_name': stepName,
        'summary': summary,
        'created_at': createdAt,
      },
      TimelineSecurityAlert(
        :final kind,
        :final title,
        :final detail,
        :final ruleTag,
        :final createdAt,
      ) =>
        {
          'kind': 'security_alert',
          'alert_kind': kind.name,
          'title': title,
          'detail': detail,
          if (ruleTag != null) 'rule_tag': ruleTag,
          'created_at': createdAt,
        },
      TimelineStateDelta(:final rev, :final entries, :final createdAt) => {
        'kind': 'state_delta',
        if (rev != null) 'rev': rev,
        'entries': entries
            .map(
              (e) => {
                'key': e.key,
                if (e.previous != null) 'previous': e.previous,
                'current': e.current,
              },
            )
            .toList(),
        'created_at': createdAt,
      },
      TimelineGenUiCard(
        :final component,
        :final schema,
        :final validationFailed,
        :final createdAt,
      ) =>
        {
          'kind': 'gen_ui',
          'component': component,
          'schema': schema,
          'validation_failed': validationFailed,
          'created_at': createdAt,
        },
      TimelineMetaFailed(
        :final createdAt,
        :final error,
        :final code,
        :final recoverable,
      ) =>
        {
          'kind': 'meta_failed',
          'created_at': createdAt,
          'error': error,
          if (code != null) 'code': code,
          'recoverable': recoverable,
        },
      TimelineReasoning(
        :final messageId,
        :final text,
        :final createdAt,
        :final streaming,
      ) =>
        {
          'kind': 'reasoning',
          'message_id': messageId,
          'text': text,
          'created_at': createdAt,
          'streaming': streaming,
        },
      TimelineProcess(
        :final steps,
        :final isRunning,
        :final forceExpand,
        :final turnKey,
      ) =>
        {
          'kind': 'process',
          'turn_key': turnKey,
          'is_running': isRunning,
          'force_expand': forceExpand,
          'steps': steps
              .map(
                (s) => {
                  'id': s.id,
                  'kind': s.kind.name,
                  'status': s.status.name,
                  'title': s.title,
                  'detail': s.detail,
                  'created_at': s.createdAt,
                  if (s.approvalId != null) 'approval_id': s.approvalId,
                },
              )
              .toList(),
        },
    };
  }

  String debugSnapshotJson({String? threadId, bool pretty = true}) {
    final map = debugSnapshot(threadId: threadId);
    final safe = _jsonSafe(map);
    return pretty
        ? const JsonEncoder.withIndent('  ').convert(safe)
        : jsonEncode(safe);
  }

  /// Best-effort JSON-safe conversion (payloads may contain odd types).
  static dynamic _jsonSafe(dynamic value) {
    if (value == null || value is num || value is String || value is bool) {
      return value;
    }
    if (value is Map) {
      return value.map((k, v) => MapEntry(k.toString(), _jsonSafe(v)));
    }
    if (value is Iterable) {
      return value.map(_jsonSafe).toList();
    }
    return value.toString();
  }

  /// Cancels subscriptions and suppresses queued notifications.
  ///
  /// The application binding calls this once. The borrowed transport is not
  /// disposed by the ViewModel.
  @override
  void dispose() {
    _disposed = true;
    _eventSub?.cancel();
    _connSub?.cancel();
    super.dispose();
  }
}
