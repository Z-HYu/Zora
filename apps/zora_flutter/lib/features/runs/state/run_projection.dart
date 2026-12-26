import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:uuid/uuid.dart';

import '../../../agent_client/event_reducer.dart';
import '../../../agent_client/models.dart';
import '../../../agent_client/run_operation.dart';
import '../../../app/app_providers.dart';
import '../../../app/runtime_events.dart';
import '../immutable_json.dart';
import '../run_repository.dart';
import 'run_event_coordinator.dart';
import 'run_operation_tracker.dart';
import 'run_scheduling.dart';
import 'runs_snapshot.dart';
import 'workspace_models.dart';

part 'run_projection.g.dart';
part 'run_commands.dart';

/// Application gateway. Construction does not open a socket or subscribe.
@Riverpod(keepAlive: true)
RunRepository runRepository(Ref ref) =>
    RunRepository(client: ref.watch(agentTransportProvider));

/// Sole publisher of the Runs workspace and timeline snapshots.
///
/// The application starts this notifier before connecting. Control responses
/// and contiguous run events update working slices in the same synchronous
/// transaction. Only [_publish] exposes them to readers. The owned coordinator
/// outlives all pages and is released with its provider container.
@Riverpod(keepAlive: true)
class RunProjection extends _$RunProjection {
  static const _uuid = Uuid();
  static const _reducer = EventReducer();
  late RunEventCoordinator _coordinator;
  late RunRepository _repository;
  late final _commands = RunOperationTracker(_uncertain);
  final _settledApprovals = <String>{};
  WorkspaceEventState? _lastWorkspace;
  List<Map<String, dynamic>>? _indexedRows;
  Map<String, Map<String, dynamic>> _rowById = const {};
  WorkspaceEventState _workspace = const WorkspaceEventState();
  List<Map<String, dynamic>> _runRows = const [];
  String? _selected;
  bool _explicitDraft = false;
  String? _draftModel;
  int _scope = 0;

  @override
  RunsSnapshot build() {
    _repository = ref.watch(runRepositoryProvider);
    _reset();
    _coordinator = RunEventCoordinator(
      repository: _repository,
      source: ref.watch(runtimeEventsProvider),
      scheduleFrame: ref.watch(runFrameSchedulerProvider),
      budget: ref.watch(runCacheBudgetProvider),
      isPinned: (id) =>
          id == _selected ||
          _commands.all.any(
            (op) => op.threadId == id && (op.busy || op.turn != null),
          ) ||
          _workspace.approvals.any((row) => row['thread_id'] == id),
      workspaceIds: () sync* {
        for (final row in _workspace.threads) {
          yield row['id'] as String;
        }
        for (final row in _workspace.approvals) {
          if (row['thread_id'] case final String id) yield id;
        }
      },
      summaryFor: (id) => RunSummary(_thread(id)),
      onAccepted: _accept,
      onControl: _control,
      pendingFor: _commands.turnFor,
      onSavedInput: _commands.remove,
      onMissingRun: _missingRun,
      onDisconnected: _disconnectCommands,
      onReconciled: _reconciled,
      onScopeChanged: _reset,
      publish: _publish,
    );
    ref.onDispose(_coordinator.dispose);
    ref.onDispose(_commands.clear);
    return RunsSnapshot(scope: _scope, connected: _repository.isConnected);
  }

  /// Idempotently opens the sole Runs subscription before the first handshake.
  void start() => _coordinator.start();

  /// The last published workspace for synchronous command validation.
  RunsSnapshot get snapshot => state;

  void _reset() {
    _scope++;
    _workspace = const WorkspaceEventState();
    _commands.clear();
    _lastWorkspace = null;
    _indexedRows = null;
    _rowById = const {};
    _settledApprovals.clear();
    _selected = null;
    _explicitDraft = false;
    _draftModel = null;
    _runRows = const [];
  }

  void _publish() {
    if (!ref.mounted || !_coordinator.isCurrent) return;
    state = RunsSnapshot(
      scope: _scope,
      connected: _repository.isConnected,
      workspace: _publishedWorkspace(),
      operations: _commands.snapshot,
      selectedThreadId: _selected,
      draftModelId: _draftModel,
      runRows: _runRows,
      byThread: _coordinator.project(
        state.scope == _scope ? state.byThread : const {},
      ),
    );
  }

  // Both full-list reconciliation and eviction consult this index. Frozen
  // rows only change when a different list is installed, never on a token.
  Map<String, dynamic>? _thread(String id) {
    final rows = _workspace.threads;
    if (!identical(rows, _indexedRows)) {
      _rowById = {
        for (final row in rows)
          if (row['id'] case final String key) key: row,
      };
      _indexedRows = rows;
    }
    return _rowById[id];
  }

  // A first send needs a selectable row even before the Runtime creates it.
  // Refreshing the confirmed list cannot drop this local-only conversation.
  WorkspaceEventState _publishedWorkspace() {
    if (identical(_workspace, _lastWorkspace) &&
        identical(state.operations, _commands.snapshot)) {
      return state.workspace;
    }
    _lastWorkspace = _workspace;
    final local = <Map<String, dynamic>>[];
    for (final op in _commands.all) {
      final turn = op.turn;
      if (turn == null || _thread(op.threadId) != null) continue;
      local.add(
        freezeRow({
          'id': op.threadId,
          'title': turn.text,
          'created_at': turn.createdAt,
          'updated_at': turn.createdAt,
          'model_id': ?turn.modelId,
          'status': op.phase.label,
        }),
      );
    }
    if (local.isEmpty) return _workspace;
    return _workspace.copyWith(
      threads: List.unmodifiable([...local.reversed, ..._workspace.threads]),
    );
  }

  void _patchThread(String id, Map<String, dynamic> changes) {
    _workspace = _workspace.copyWith(
      threads: List.unmodifiable([
        freezeRow({...?_thread(id), 'id': id, ...changes}),
        for (final row in _workspace.threads)
          if (row['id'] != id) row,
      ]),
    );
  }

  void _accept(ZoraEvent event, RunTimelineState run) {
    final id = event.threadId!;
    final runId = event.runId!;
    // The Runtime can cancel an interrupted creation before run.started.
    final started = event.type == 'run.started';
    final turn = _commands.turnFor(id);
    _observeExecution(event, run);
    if (started && !event.isReplay) {
      if (_selected == null && !_explicitDraft) _select(id);
      _coordinator.fetchThreads();
    }
    if (event.type.startsWith('run.')) {
      // Filling a gap in a previous turn must never steal execution controls.
      final row = _thread(id);
      final summary = RunSummary(row);
      final latestSeq = summary.runSeq;
      // A local reservation gates sends but must not hide another device's
      // confirmed execution from its own lifecycle updates.
      final active = summary.activeRunId;
      // A first live delta can precede both the list and run.started. Its
      // replayed prefix is authoritative if no newer turn owns this thread.
      final isNewer = latestSeq != null
          ? event.runSeq! > latestSeq
          : !event.isReplay ||
                (active == null && row?['latest_run_id'] == null);
      final revision = summary.eventSeq;
      final same = row?['latest_run_id'] == runId || active == runId;
      if ((same && (revision == null || event.seq >= revision)) || isNewer) {
        _patchThread(id, {
          'active_run_id': run.isTerminal ? null : runId,
          'latest_run_id': runId,
          'latest_run_seq': event.runSeq,
          'latest_event_seq': event.seq,
          if (row == null && turn?.runId == runId) 'title': turn?.turn?.text,
          if (started && turn?.runId == runId) 'model_id': ?turn?.turn?.modelId,
          'status': run.runStatus,
          'updated_at': event.createdAt,
          if (event.type == 'run.model_changed')
            'model_id': event.payload['model_id'],
        });
      }
    }
    if (event.type == 'approval.resolved' || event.type == 'approval.expired') {
      if (event.payload['approval_id'] case final String approval) {
        _settledApprovals.add(approval);
        _workspace = _workspace.copyWith(
          approvals: List.unmodifiable(
            _workspace.approvals.where((row) => row['id'] != approval),
          ),
        );
      }
    }
    if (!event.isReplay && event.type.startsWith('approval.')) {
      _coordinator.fetchApprovals();
    }
  }

  // A delete broadcast, reconnect snapshot and rejected stale send all
  // invalidate the same local state, including outstanding read cursors.
  void _applyWorkspace(WorkspaceEventState next, Set<String> removed) {
    for (final id in removed) {
      _forgetThread(id);
    }
    _workspace = WorkspaceEventState(
      threads: removed.isEmpty && identical(next.threads, _workspace.threads)
          ? _workspace.threads
          : List.unmodifiable(
              next.threads
                  .where(
                    (row) =>
                        row['id'] is String &&
                        !_coordinator.isRemoved(row['id'] as String),
                  )
                  .map(_mergeSummary),
            ),
      approvals:
          removed.isEmpty && identical(next.approvals, _workspace.approvals)
          ? _workspace.approvals
          : List.unmodifiable(
              next.approvals
                  .where((row) {
                    final owner = row['thread_id'];
                    return !_settledApprovals.contains(row['id']) &&
                        (owner is! String || !_coordinator.isRemoved(owner));
                  })
                  .map(freezeRow),
            ),
    );
  }

  bool _control(ZoraEvent event) {
    final payload = event.payload as Map;
    final id = payload['thread_id'] ?? event.threadId;
    final next = _reducer.reduceWorkspace(_workspace, event);
    if (next != null) {
      final removed = event.type == 'thread.list_response'
          ? _coordinator.reconcileThreads(next.threads)
          : _reducer.removedThreadIds(event);
      _applyWorkspace(next, removed);
    }
    switch (event.type) {
      case 'thread.created':
      case 'thread.renamed':
        if (id is String) _renamed(id, payload['title']);
        _coordinator.fetchThreads();
      case 'run.list_response':
        final runs = payload['runs'];
        if (id != _selected || runs is! List) return false;
        _runRows = List.unmodifiable(runs.whereType<Map>().map(freezeRow));
      case 'thread.list_response':
        _reconcileWorkspace();
        _replaySelected();
      case 'approval.list_response':
        _reconcileApprovals();
      case 'command.ack':
      case 'device.command_rejected':
      case 'error':
        return _receipt(event);
      default:
        return next != null;
    }
    return true;
  }

  void _replaySelected() {
    final id = _selected;
    if (id == null) return;
    final runId = RunSummary(_thread(id)).activeRunId;
    if (runId != null) _coordinator.replayUnseen(id, runId);
  }

  void _select(String? id) {
    _explicitDraft = id == null;
    _selected = id;
    _runRows = const [];
    _draftModel = null;
    if (id != null) {
      _coordinator.open(id);
      _replaySelected();
    }
  }

  /// Keeps a new conversation under user control after the first edit.
  void claimDraft() {
    if (_selected == null) _explicitDraft = true;
  }

  /// Whether the current Runtime scope has confirmed this thread's removal.
  bool wasThreadRemoved(String id) => _coordinator.isRemoved(id);

  /// Opens a conversation once, independently of its live execution.
  void selectThread(String? id) {
    if (id == null) claimDraft();
    if (_selected == id || (id != null && _coordinator.isRemoved(id))) return;
    _select(id);
    _publish();
  }

  /// Requests only failed reads, preserving the last contiguous prefix.
  void retrySync(String id) => _coordinator.retry(id);

  /// Requests the next older page if its previous cursor was confirmed.
  void loadOlderMessages(String id) => _coordinator.loadOlder(id);

  /// Selects a draft model without changing an active execution.
  void selectDraftModel(String id) {
    claimDraft();
    _draftModel = id;
    _publish();
  }

  /// A snapshot may have been read before events already applied locally.
  /// Keep newer lifecycle fields while still accepting title-only edits.
  Map<String, dynamic> _mergeSummary(Map<String, dynamic> row) {
    final current = _thread(row['id'] as String);
    if (current != null && RunSummary(current).isNewerThan(RunSummary(row))) {
      return freezeRow({...row, ...current, 'title': ?row['title']});
    }
    return freezeRow(row);
  }
}
