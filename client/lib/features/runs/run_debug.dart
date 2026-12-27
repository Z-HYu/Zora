part of 'run_actions.dart';

/// Builds diagnostic exports on demand without attaching another event reader.
extension RunDebug on RunActions {
  /// Only fetch execution records when the user opens the inspector.
  void loadRunRecords() {
    final threadId = selectedThreadId;
    if (threadId != null) _repository.fetchRuns(threadId);
  }

  /// Snapshot for the session debug panel (current selection + workspace).
  Map<String, dynamic> debugSnapshot({
    String? threadId,
    AppLocalizations? strings,
  }) {
    final id = threadId ?? selectedThreadId;
    final threadRow = _thread(id);
    final timeline = id != null ? timelineFor(id) : const RunTimelineState();
    final items = id != null
        ? buildTimelineItems(timeline, strings: strings ?? _strings())
        : <TimelineItem>[];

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
          'rule_tag': ?ruleTag,
          'created_at': createdAt,
        },
      TimelineStateDelta(:final rev, :final entries, :final createdAt) => {
        'kind': 'state_delta',
        'rev': ?rev,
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
          'code': ?code,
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

  String debugSnapshotJson({
    String? threadId,
    bool pretty = true,
    AppLocalizations? strings,
  }) {
    final map = debugSnapshot(threadId: threadId, strings: strings);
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
}
