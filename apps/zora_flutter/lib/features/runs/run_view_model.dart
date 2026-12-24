/// Runs 工作区状态中枢（ViewModel）。
///
/// # 本文件包含
/// - 订阅 [RunRepository.events]（全 app runs 路径应只有这一处订阅）
/// - 用 [EventReducer] 维护：
///   - workspace：`runs` / `approvals` 列表
///   - 每 run 的 [RunTimelineState]
/// - 选中 run、createRun、resolveApproval、loadTimeline / replay
///
/// # 谁消费
/// - [RunListSidebar]、[RunPage]、[RunTimeline]、[ApprovalsPanel]（经 shell）
///
/// # 未来扩展
/// - 拆 `WorkspaceViewModel`（列表）与 `RunDetailViewModel`（单 run）若本类过大
/// - 强类型 `RunSummary` / `ApprovalSummary` 替换 `List<dynamic>`
/// - cancel / pause / resume：加 action 方法并转 Repository
/// - **禁止**再让 Widget 直接 `AgentClient().events.listen`
///
/// 详见 `lib/README.md` §4 事件流。
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../agent_client/agent_client.dart';
import 'run_repository.dart';
import 'widgets/timeline_builder.dart';

/// R0 single writer for the Runs workspace and timeline state.
///
/// Owned by the root container through LegacyRunBinding, started before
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
  final Map<String, RunTimelineState> _timelines = {};
  List<Map<String, dynamic>> _models = const [];
  String? _selectedRunId;
  String? _draftModelId;
  bool _started = false;
  bool _disposed = false;
  bool _notifyScheduled = false;

  /// Optimistic event ids (stripped when real server events arrive).
  final Set<String> _optimisticEventIds = {};

  List<dynamic> get runs => _workspace.runs;
  List<dynamic> get approvals => _workspace.approvals;
  List<Map<String, dynamic>> get models => List.unmodifiable(
    _models.where((m) => (m['purpose']?.toString() ?? 'chat') == 'chat'),
  );
  List<Map<String, dynamic>> get imageModels => List.unmodifiable(
    _models.where((m) => m['purpose']?.toString() == 'image_generation'),
  );
  bool get hasActiveImageModel =>
      imageModels.any((m) => m['isActive'] == 1 || m['isActive'] == true);
  bool get supportsSkillSelection => _repository.supportsSkillSelection;
  String? get selectedRunId => _selectedRunId;

  RunTimelineState timelineFor(String runId) =>
      _timelines[runId] ?? const RunTimelineState();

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

  /// Installs the event and connection subscriptions once.
  ///
  /// Repeated start calls are ignored. Fetch run summaries, pending approvals,
  /// and models on connection; this is not a proof of complete history.
  void start() {
    if (_started) return;
    _started = true;

    _eventSub = _repository.events.listen(_onEvent);
    _connSub = _repository.connectionStatus.listen((connected) {
      if (connected) {
        _repository.fetchRuns();
        _repository.fetchPendingApprovals();
        _repository.fetchModels();
      }
    });

    if (_repository.isConnected) {
      _repository.fetchRuns();
      _repository.fetchPendingApprovals();
      _repository.fetchModels();
    }
  }

  void _onEvent(ZoraEvent event) {
    // Replay events only update timeline; coalesce notifies via _notifyLater.
    if (event.isReplay) {
      if (_applyTimelineEvent(event)) {
        _notifyLater();
      }
      return;
    }

    var changed = false;

    if (event.type == 'model.list_response' && event.payload is Map) {
      final entries = (event.payload as Map)['models'];
      if (entries is List) {
        _models = entries
            .whereType<Map>()
            .map((model) => Map<String, dynamic>.from(model))
            .toList(growable: false);
        changed = true;
      }
    }

    final removed = _reducer.removedHistoryIds(event);
    if (removed.isNotEmpty) {
      _timelines.removeWhere((id, _) => removed.contains(id));
      if (removed.contains(_selectedRunId)) _selectedRunId = null;
      changed = true;
    }

    if (_applyRunPatch(event)) changed = true;

    final nextWorkspace = _reducer.reduceWorkspace(_workspace, event);
    if (nextWorkspace != null) {
      _workspace = nextWorkspace;
      changed = true;
    }

    // Lifecycle: refresh lists; auto-select new runs
    if (event.type == 'run.started') {
      _repository.fetchRuns();
      if (event.runId != null) {
        _selectedRunId = event.runId;
        changed = true;
      }
    } else if (event.type == 'run.completed' ||
        event.type == 'run.failed' ||
        event.type == 'run.status_changed') {
      _repository.fetchRuns();
    } else if (event.type == 'approval.requested' ||
        event.type == 'approval.resolved') {
      _repository.fetchPendingApprovals();
      _repository.fetchRuns();
    }

    if (_applyTimelineEvent(event)) {
      changed = true;
    }

    if (changed) _notifyLater();
  }

  bool _applyRunPatch(ZoraEvent event) {
    final runId = event.runId;
    if (runId == null || event.payload is! Map) return false;
    if (event.type != 'run.status_changed' &&
        event.type != 'run.model_changed') {
      return false;
    }

    final index = _workspace.runs.indexWhere(
      (run) => run is Map && run['id']?.toString() == runId,
    );
    if (index < 0) return false;

    final updated = Map<String, dynamic>.from(_workspace.runs[index] as Map);
    final payload = Map<String, dynamic>.from(event.payload as Map);
    if (event.type == 'run.status_changed') {
      updated['status'] = payload['status'];
    } else {
      updated['modelId'] = payload['model_id'];
    }
    updated['updatedAt'] = event.createdAt;
    final nextRuns = [..._workspace.runs]..[index] = updated;
    _workspace = _workspace.copyWith(runs: nextRuns);
    return true;
  }

  bool _applyTimelineEvent(ZoraEvent event) {
    final runId = event.runId;
    if (runId == null) return false;

    // Peel optimistic stubs as real server events arrive (avoid flicker/dupes).
    if (!event.eventId.startsWith('opt_')) {
      if (event.type == 'run.started') {
        // Keep optimistic user bubble; only remove optimistic "started".
        _rebuildTimelineWithout(
          runId,
          (e) => e.eventId.startsWith('opt_') && e.type == 'run.started',
        );
      } else if (event.type == 'message.delta' ||
          event.type == 'message.started' ||
          event.type == 'message.completed') {
        final payload = event.payload;
        if (payload is Map && payload['role']?.toString() == 'user') {
          // Real user message replaces all optimistic stubs for this run.
          _rebuildTimelineWithout(runId, (e) => e.eventId.startsWith('opt_'));
        }
      }
    }

    final current = _timelines[runId] ?? const RunTimelineState();
    final next = _reducer.reduceTimeline(current, event);
    if (next == null) return false;
    _timelines[runId] = next;
    return true;
  }

  void _rebuildTimelineWithout(
    String runId,
    bool Function(ZoraEvent e) removeIf,
  ) {
    final current = _timelines[runId];
    if (current == null) return;
    final kept = current.events.where((e) => !removeIf(e)).toList();
    if (kept.length == current.events.length) return;

    var rebuilt = const RunTimelineState();
    for (final e in kept) {
      rebuilt = _reducer.reduceTimeline(rebuilt, e) ?? rebuilt;
    }
    _timelines[runId] = rebuilt;
  }

  void selectRun(String? runId) {
    if (_selectedRunId == runId) return;
    _selectedRunId = runId;
    if (runId != null) {
      _ensureTimelineLoaded(runId);
    }
    _notifyLater();
  }

  /// Delete a session/run. Clears local timeline cache and selection if needed.
  void deleteRun(String runId) {
    if (_selectedRunId == runId) {
      _selectedRunId = null;
    }
    _timelines.remove(runId);
    // Optimistic remove from workspace list
    final nextRuns = _workspace.runs
        .where((r) => !(r is Map && r['id'] == runId))
        .toList();
    _workspace = _workspace.copyWith(runs: nextRuns);
    _repository.deleteRun(runId);
    _notifyLater();
  }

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

  String? get composerModelId => _modelIdForCreate(selectedRunId);

  void selectComposerModel(String modelId) {
    final runId = selectedRunId;
    if (runId != null) {
      setRunModel(runId, modelId);
      return;
    }
    _draftModelId = modelId;
    _notifyLater();
  }

  String? _modelIdForCreate(String? runId) {
    if (runId == null) {
      if (_draftModelId != null &&
          models.any((model) => model['id'] == _draftModelId)) {
        return _draftModelId;
      }
    } else {
      for (final run in runs.whereType<Map>()) {
        if (run['id']?.toString() != runId) continue;
        final id = run['modelId']?.toString();
        if (id != null && id.isNotEmpty) return id;
      }
    }
    for (final model in models) {
      if (model['isActive'] == 1 || model['isActive'] == true) {
        final id = model['id']?.toString();
        if (id != null && id.isNotEmpty) return id;
      }
    }
    return null;
  }

  /// Prepare timeline for [runId] (safe during widget build/initState).
  ///
  /// Keeps already-buffered live/optimistic events. Only requests replay when
  /// empty (or [forceReplay]). Notifications are always deferred.
  void loadTimeline(String runId, {bool forceReplay = false}) {
    final changed = _ensureTimelineLoaded(runId, forceReplay: forceReplay);
    if (changed || forceReplay) {
      _notifyLater();
    }
  }

  /// Returns true if state changed (cleared buffer / started replay).
  bool _ensureTimelineLoaded(String runId, {bool forceReplay = false}) {
    final existing = _timelines[runId];
    if (!forceReplay && existing != null && existing.events.isNotEmpty) {
      return false;
    }
    // Do not wipe optimistic-only timelines with a destructive clear unless forced.
    if (forceReplay) {
      _timelines[runId] = const RunTimelineState();
      _repository.replayRun(runId);
      return true;
    }
    if (existing == null || existing.events.isEmpty) {
      _timelines.putIfAbsent(runId, () => const RunTimelineState());
      // Skip replay for brand-new local runs that have no server history yet;
      // live stream will fill. Replay is still useful for older runs.
      final hasOptimisticOnly =
          existing?.events.every((e) => e.eventId.startsWith('opt_')) ?? false;
      if (!hasOptimisticOnly) {
        _repository.replayRun(runId);
      }
      return true;
    }
    return false;
  }

  String _newLocalId(String prefix) =>
      '${prefix}_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';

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
      final isImage = type == 'image' ||
          (mime != null && mime.startsWith('image/'));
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

  /// Immediately show the user bubble (and optional run.started) before the
  /// server stream arrives.
  void _injectOptimisticUserTurn(
    String runId,
    String prompt, {
    required bool isNewRun,
    String? modelId,
    required String privacyMode,
    Map<String, dynamic>? skillSelection,
    List<Map<String, dynamic>>? input,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch;
    var state = _timelines[runId] ?? const RunTimelineState();

    void apply(ZoraEvent e) {
      _optimisticEventIds.add(e.eventId);
      state = _reducer.reduceTimeline(state, e) ?? state;
    }

    // New run, empty timeline, or a follow-up after the previous turn finished:
    // emit run.started so isTerminal clears and the turn splits correctly.
    if (isNewRun || state.events.isEmpty || state.isTerminal) {
      apply(
        ZoraEvent(
          eventId: _newLocalId('opt_start'),
          type: 'run.started',
          runId: runId,
          seq: 0,
          createdAt: now,
          source: 'system',
          scope: 'local',
          payload: {'status': 'running', 'optimistic': true},
        ),
      );
    }

    final attachments = _extractAttachmentsFromInput(input);
    final msgId = _newLocalId('opt_msg');
    apply(
      ZoraEvent(
        eventId: _newLocalId('opt_ms'),
        type: 'message.started',
        runId: runId,
        seq: 0,
        createdAt: now + 1,
        source: 'agent',
        scope: 'local',
        payload: {
          'message_id': msgId,
          'role': 'user',
          'optimistic': true,
          'privacy_mode': privacyMode,
          if (attachments.isNotEmpty) 'attachments': attachments,
          if (input?.any((part) => part['intent'] == 'image.generate') == true)
            'direct_image': true,
          'skill_selection': ?skillSelection,
        },
      ),
    );
    apply(
      ZoraEvent(
        eventId: _newLocalId('opt_md'),
        type: 'message.delta',
        runId: runId,
        seq: 0,
        createdAt: now + 2,
        source: 'agent',
        scope: 'local',
        payload: {
          'message_id': msgId,
          'role': 'user',
          'delta': prompt,
          'optimistic': true,
        },
      ),
    );
    apply(
      ZoraEvent(
        eventId: _newLocalId('opt_mc'),
        type: 'message.completed',
        runId: runId,
        seq: 0,
        createdAt: now + 3,
        source: 'agent',
        scope: 'local',
        payload: {'message_id': msgId, 'role': 'user', 'optimistic': true},
      ),
    );

    _timelines[runId] = state;

    // Ensure workspace list shows this run immediately.
    final exists = _workspace.runs.any((r) => r is Map && r['id'] == runId);
    if (!exists) {
      final title = prompt.trim().length > 30
          ? '${prompt.trim().substring(0, 28)}...'
          : prompt.trim();
      _workspace = _workspace.copyWith(
        runs: [
          {
            'id': runId,
            'modelId': ?modelId,
            'status': 'running',
            'title': title,
            'createdAt': now,
            'updatedAt': now,
          },
          ..._workspace.runs,
        ],
      );
    }
  }

  bool canRetryTurn(String runId, TimelineUserMessage message) {
    final timeline = timelineFor(runId);
    return timeline.isTerminal &&
        timeline.pendingApprovals.isEmpty &&
        !message.isRemote &&
        message.attachments.every((file) => file.path?.isNotEmpty == true);
  }

  void retryTurn(String runId, TimelineUserMessage message) {
    // Recheck synchronously: a second click can precede the optimistic rebuild.
    if (!canRetryTurn(runId, message)) return;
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
      runId: runId,
      input: input,
      skillSelection: message.skillSelection,
      privacyMode: message.privacyMode,
    );
  }

  void createRun(
    String prompt, {
    String? runId,
    List<Map<String, dynamic>>? input,
  }) => createSkillRun(prompt, runId: runId, input: input);

  void createSkillRun(
    String prompt, {
    String? runId,
    List<Map<String, dynamic>>? input,
    Map<String, dynamic>? skillSelection,
    String privacyMode = 'allow_cloud',
  }) {
    // Client-generated id so UI can bind timeline before the first server event.
    final isNew = runId == null && _selectedRunId == null;
    final effectiveId = runId ?? _selectedRunId ?? _newLocalId('run');
    final text = prompt.trim().isEmpty ? '（空消息）' : prompt;

    final modelId = isNew ? composerModelId : _modelIdForCreate(effectiveId);
    if (isNew) _draftModelId = null;
    _selectedRunId = effectiveId;
    _injectOptimisticUserTurn(
      effectiveId,
      text,
      isNewRun: isNew,
      modelId: modelId,
      privacyMode: privacyMode,
      input: input,
      skillSelection: skillSelection,
    );
    unawaited(
      _dispatchCreateRun(
        effectiveId,
        text,
        input,
        skillSelection,
        privacyMode,
        modelId,
      ),
    );
    _notifyLater();
  }

  Future<void> _dispatchCreateRun(
    String runId,
    String text,
    List<Map<String, dynamic>>? input,
    Map<String, dynamic>? skillSelection,
    String privacyMode,
    String? modelId,
  ) async {
    final sent = await _repository.createRun(
      text,
      skillSelection: skillSelection,
      privacyMode: privacyMode,
      runId: runId,
      input: input,
      modelId: modelId,
    );
    if (!sent) {
      _injectRunFailed(
        runId,
        '未连接到 Agent Runtime（${_repository.agentUrl}）。请先 make dev-agent / pnpm dev:agent。',
      );
      _notifyLater();
    }
  }

  void _injectRunFailed(String runId, String error) {
    final now = DateTime.now().millisecondsSinceEpoch;
    var state = _timelines[runId] ?? const RunTimelineState();
    final failed = ZoraEvent(
      eventId: _newLocalId('opt_fail'),
      type: 'run.failed',
      runId: runId,
      seq: 0,
      createdAt: now,
      source: 'system',
      scope: 'local',
      payload: {'status': 'failed', 'error': error},
    );
    state = _reducer.reduceTimeline(state, failed) ?? state;
    _timelines[runId] = state;
  }

  void resolveApproval(String approvalId, String decision) {
    _repository.resolveApproval(approvalId, decision);
  }

  String cleanTitle(String? rawTitle) {
    if (rawTitle == null) return 'Untitled Run';
    var clean = rawTitle.replaceFirst(RegExp(r'^(清理任务|测试任务):\s*'), '');
    if ((clean.startsWith('"') && clean.endsWith('"')) ||
        (clean.startsWith("'") && clean.endsWith("'"))) {
      if (clean.length >= 2) {
        clean = clean.substring(1, clean.length - 1);
      }
    }
    return clean.trim();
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

  /// Snapshot for the session debug panel (current selection + workspace).
  Map<String, dynamic> debugSnapshot({String? runId}) {
    final id = runId ?? _selectedRunId;
    Map<String, dynamic>? runRow;
    if (id != null) {
      for (final r in _workspace.runs) {
        if (r is Map && r['id'] == id) {
          runRow = Map<String, dynamic>.from(r);
          break;
        }
      }
    }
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
        'selected_run_id': _selectedRunId,
        'runs_count': _workspace.runs.length,
        'approvals_count': _workspace.approvals.length,
        'runs': _workspace.runs,
        'approvals': _workspace.approvals,
        'cached_timeline_run_ids': _timelines.keys.toList(),
      },
      'selected_run': {
        'run_id': id,
        'run_row': runRow,
        'title': runRow != null
            ? cleanTitle(runRow['title']?.toString())
            : null,
        'status': runRow?['status'],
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
      TimelineMetaCompleted(:final createdAt, :final durationMs, :final toolCount) => {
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

  String debugSnapshotJson({String? runId, bool pretty = true}) {
    final map = debugSnapshot(runId: runId);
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
