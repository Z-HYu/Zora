/// Temporary Listenable adapter for widgets that predate the Runs projection.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../agent_client/event_reducer.dart';
import 'run_repository.dart';
import 'state/run_drafts.dart';
import 'state/run_projection.dart';
import 'state/runs_snapshot.dart';
import 'state/workspace_models.dart';
import 'widgets/timeline_builder.dart';

/// Reads the same immutable projection as Riverpod consumers and forwards
/// explicit actions. It owns neither event subscriptions nor business state.
class RunViewModel extends ChangeNotifier {
  RunViewModel(this._projection, this._repository, this.drafts) {
    _stopListening = _projection.listenForChanges(_notifyLater);
  }

  final RunProjection _projection;
  final RunRepository _repository;

  /// Container-owned text drafts survive editor and route disposal.
  final RunDrafts drafts;
  late final VoidCallback _stopListening;
  bool _disposed = false;
  bool _notifyScheduled = false;

  RunsSnapshot get _snapshot => _projection.snapshot;
  WorkspaceEventState get _workspace => _snapshot.workspace;
  String? get _draftModelId => _snapshot.draftModelId;
  List<Map<String, dynamic>> get _models => _snapshot.models;

  List<Map<String, dynamic>> get threads => _workspace.threads;
  List<Map<String, dynamic>> get approvals => _workspace.approvals;
  List<Map<String, dynamic>> get models =>
      List.unmodifiable(_models.where((m) => ModelConfig(m).purpose == 'chat'));
  List<Map<String, dynamic>> get imageModels => List.unmodifiable(
    _models.where((m) => ModelConfig(m).purpose == 'image_generation'),
  );
  bool get hasActiveImageModel =>
      imageModels.any((m) => ModelConfig(m).isActive);
  bool get supportsSkillSelection => _repository.supportsSkillSelection;
  String? get selectedThreadId => _snapshot.selectedThreadId;
  int get scope => _snapshot.scope;

  /// Only a confirmed execution may receive pause, model or stop commands.
  String? get confirmedActiveRunId =>
      RunSummary(_thread(selectedThreadId)).activeRunId;

  Map<String, dynamic>? _thread(String? id) =>
      threads.where((row) => row['id'] == id).firstOrNull;

  String? get activeRunId {
    final id = selectedThreadId;
    if (id == null) return null;
    final turn = timelineFor(id).pendingTurn;
    return confirmedActiveRunId ??
        (turn != null && turn.busy ? turn.runId : null);
  }

  bool get canSend => _snapshot.canSend && _repository.isConnected;
  RunTimelineState timelineFor(String threadId) =>
      _snapshot.timelineFor(threadId);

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

  /// Idempotent for callers that attach after bootstrap.
  void start() => _projection.start();

  /// Reserve the new conversation for the user's unsent input.
  void claimDraft() => _projection.claimDraft();

  /// Returns true only for a confirmed removal in this Runtime scope.
  bool wasThreadRemoved(String id) => _projection.wasThreadRemoved(id);

  void selectThread(String? threadId) => _projection.selectThread(threadId);

  bool canRetrySync(String threadId) =>
      _repository.isConnected && _snapshot.byThread[threadId]?.canRetry == true;

  void retrySync(String threadId) => _projection.retrySync(threadId);

  bool hasOlderMessages(String threadId) =>
      _snapshot.byThread[threadId]?.hasOlder == true;

  void loadOlderMessages(String threadId) =>
      _projection.loadOlderMessages(threadId);

  /// Retain the local timeline until the Runtime confirms deletion.
  void deleteThread(String threadId) => _projection.deleteThread(threadId);

  void renameThread(String threadId, String title) {
    if (title.trim().isNotEmpty) {
      _projection.renameThread(threadId, title.trim());
    }
  }

  void cancelRun(String runId) => _projection.controlRun('run.cancel', runId);

  void pauseRun(String runId) {
    _projection.controlRun('run.pause', runId);
  }

  void resumeRun(String runId) {
    _projection.controlRun('run.resume', runId);
  }

  void setRunModel(String runId, String modelId) {
    _projection.controlRun('run.model.set', runId, modelId: modelId);
  }

  void revealArtifact(String path) {
    _repository.revealArtifact(path);
  }

  String? get composerModelId {
    if (_draftModelId != null &&
        models.any((model) => model['id'] == _draftModelId)) {
      return _draftModelId;
    }
    final pinned = RunSummary(_thread(selectedThreadId)).modelId;
    if (pinned != null && pinned.isNotEmpty) return pinned;
    for (final model in models.map(ModelConfig.new)) {
      if (model.isActive) return model.id;
    }
    return null;
  }

  void selectComposerModel(String modelId) {
    final active = confirmedActiveRunId;
    if (active != null) {
      setRunModel(active, modelId);
    } else {
      _projection.selectDraftModel(modelId);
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
    final op = message.delivery;
    final eligible = op == null
        ? timeline.isTerminal
        : op.failed && timeline.pendingTurn?.commandId == op.commandId;
    return eligible &&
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

  /// Forward the input and the presentation metadata for its local echo.
  void createSkillRun(
    String prompt, {
    String? threadId,
    List<Map<String, dynamic>>? input,
    Map<String, dynamic>? skillSelection,
    String privacyMode = 'allow_cloud',
  }) {
    final attachments = _extractAttachmentsFromInput(input);
    _projection.submit(
      prompt.trim().isEmpty ? '（空消息）' : prompt,
      threadId: threadId,
      modelId: composerModelId,
      input: input,
      skillSelection: skillSelection,
      privacyMode: privacyMode,
      echo: {
        if (attachments.isNotEmpty) 'attachments': attachments,
        if (input?.any((part) => part['intent'] == 'image.generate') == true)
          'direct_image': true,
      },
    );
  }

  /// Bind approvals to the original execution even when another thread is open.
  void resolveApproval(String approvalId, String decision) =>
      _projection.resolveApproval(approvalId, decision);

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
    final id = threadId ?? selectedThreadId;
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
        'selected_thread_id': selectedThreadId,
        'active_run_id': confirmedActiveRunId,
        'pending_command_id': ?timeline.pendingTurn?.commandId,
        'delivery_phase': ?timeline.pendingTurn?.phase.label,
        'threads_count': _workspace.threads.length,
        'approvals_count': _workspace.approvals.length,
        'threads': _workspace.threads,
        'approvals': _workspace.approvals,
        'cached_timeline_thread_ids': _snapshot.byThread.keys.toList(),
      },
      'selected_thread': {
        'thread_id': id,
        'thread_row': threadRow,
        'runs': id == selectedThreadId ? _snapshot.runRows : const [],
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

  /// Detach only the bridge. The application owns the projection.
  @override
  void dispose() {
    _disposed = true;
    _stopListening();
    super.dispose();
  }
}
