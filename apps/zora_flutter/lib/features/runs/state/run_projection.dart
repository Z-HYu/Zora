import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:uuid/uuid.dart';

import '../../../agent_client/event_reducer.dart';
import '../../../agent_client/models.dart';
import '../../../app/app_providers.dart';
import '../immutable_json.dart';
import '../run_repository.dart';
import 'run_event_coordinator.dart';
import 'runs_snapshot.dart';

part 'run_projection.g.dart';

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
  final _creating = <String, String>{};
  WorkspaceEventState _workspace = const WorkspaceEventState();
  List<Map<String, dynamic>> _models = const [];
  List<Map<String, dynamic>> _runRows = const [];
  String? _selected;
  String? _draftModel;
  int _scope = 0;

  @override
  RunsSnapshot build() {
    _repository = ref.watch(runRepositoryProvider);
    _reset();
    _coordinator = RunEventCoordinator(
      repository: _repository,
      workspaceIds: () sync* {
        for (final row in _workspace.threads) {
          yield row['id'] as String;
        }
        for (final row in _workspace.approvals) {
          if (row['thread_id'] case final String id) yield id;
        }
      },
      activeFor: _activeFor,
      onAccepted: _accept,
      onControl: _control,
      onMissingRun: (id, runId) => _reject(id, runId, '运行未创建，请重新发送。'),
      onScopeChanged: _reset,
      publish: _publish,
    );
    ref.onDispose(_coordinator.dispose);
    return RunsSnapshot(scope: _scope, connected: _repository.isConnected);
  }

  /// Idempotently opens the sole Runs subscription before the first handshake.
  void start() => _coordinator.start();

  /// Current snapshot for the temporary Listenable bridge.
  RunsSnapshot get snapshot => state;

  /// Registers a bridge listener. Its owner removes it before disposal.
  void Function() listenForChanges(void Function() listener) =>
      listenSelf((_, _) => listener());

  void _reset() {
    _scope++;
    _workspace = const WorkspaceEventState();
    _creating.clear();
    _selected = null;
    _draftModel = null;
    _models = const [];
    _runRows = const [];
  }

  void _publish() {
    if (!ref.mounted || !_coordinator.isCurrent) return;
    state = RunsSnapshot(
      scope: _scope,
      connected: _repository.isConnected,
      workspace: _workspace,
      selectedThreadId: _selected,
      draftModelId: _draftModel,
      models: _models,
      runRows: _runRows,
      byThread: _coordinator.project(
        state.scope == _scope ? state.byThread : const {},
        _thread,
      ),
    );
  }

  Map<String, dynamic>? _thread(String id) =>
      _workspace.threads.where((row) => row['id'] == id).firstOrNull;

  String? _activeFor(String id) =>
      _creating[id] ?? _thread(id)?['active_run_id'] as String?;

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
    if ((started || run.isTerminal) && _creating[id] == runId) {
      _creating.remove(id);
    }
    if (started && !event.isReplay) {
      if (_selected == null) _select(id);
      _coordinator.fetchThreads();
    }
    if (event.type.startsWith('run.')) {
      // Filling a gap in a previous turn must never steal execution controls.
      final row = _thread(id);
      final latestSeq = row?['latest_run_seq'] as int?;
      // A local reservation gates sends but must not hide another device's
      // confirmed execution from its own lifecycle updates.
      final active = row?['active_run_id'] as String?;
      // A first live delta can precede both the list and run.started. Its
      // replayed prefix is authoritative if no newer turn owns this thread.
      final isNewer = latestSeq != null
          ? event.runSeq! > latestSeq
          : !event.isReplay ||
                (active == null && row?['latest_run_id'] == null);
      if (active == runId || (!_creating.containsKey(id) && isNewer)) {
        _patchThread(id, {
          'active_run_id': run.isTerminal ? null : runId,
          'latest_run_id': runId,
          'latest_run_seq': event.runSeq,
          'status': run.runStatus,
          'updated_at': event.createdAt,
          if (event.type == 'run.model_changed')
            'model_id': event.payload['model_id'],
        });
      }
    }
    if (!event.isReplay && event.type.startsWith('approval.')) {
      _repository.fetchPendingApprovals();
    }
  }

  bool _control(ZoraEvent event) {
    final payload = event.payload as Map;
    final id = payload['thread_id'] ?? event.threadId;
    final runId = payload['run_id'] ?? event.runId;
    final next = _reducer.reduceWorkspace(_workspace, event);
    if (next != null) {
      final removed = event.type == 'thread.list_response'
          ? _coordinator.reconcileThreads(next.threads)
          : _reducer.removedThreadIds(event);
      for (final id in removed) {
        _coordinator.remove(id);
        _creating.remove(id);
        if (id == _selected) _select(null);
      }
      _workspace = WorkspaceEventState(
        threads: identical(next.threads, _workspace.threads)
            ? _workspace.threads
            : List.unmodifiable(
                next.threads
                    .where(
                      (row) =>
                          row['id'] is String &&
                          !_coordinator.isRemoved(row['id'] as String),
                    )
                    .map(freezeRow),
              ),
        approvals:
            removed.isEmpty && identical(next.approvals, _workspace.approvals)
            ? _workspace.approvals
            : List.unmodifiable(
                next.approvals
                    .where((row) {
                      final owner = row['thread_id'];
                      return owner is! String || !_coordinator.isRemoved(owner);
                    })
                    .map(freezeRow),
              ),
      );
    }
    switch (event.type) {
      case 'model.list_response':
        final models = payload['models'];
        if (models is! List) return false;
        _models = List.unmodifiable(models.whereType<Map>().map(freezeRow));
      case 'thread.created':
      case 'thread.renamed':
        _coordinator.fetchThreads();
        return false;
      case 'run.list_response':
        final runs = payload['runs'];
        if (id != _selected || runs is! List) return false;
        _runRows = List.unmodifiable(runs.whereType<Map>().map(freezeRow));
      case 'thread.list_response':
        _replaySelected();
      case 'device.command_rejected':
      case 'error':
        if (id is! String ||
            runId is! String ||
            !const {
              'run.create',
              'device.command',
            }.contains(payload['command_type']) ||
            !_reject(
              id,
              runId,
              (payload['message'] ?? payload['error'])?.toString() ?? '执行请求失败',
            )) {
          return false;
        }
        _coordinator.fetchThreads();
      default:
        return next != null;
    }
    return true;
  }

  void _replaySelected() {
    final id = _selected;
    if (id == null || _creating.containsKey(id)) return;
    final runId = _activeFor(id);
    if (runId != null) _coordinator.replayUnseen(id, runId);
  }

  void _select(String? id) {
    _selected = id;
    _runRows = const [];
    _draftModel = null;
    if (id != null) {
      _coordinator.open(id);
      _replaySelected();
    }
  }

  /// Opens a conversation once, independently of its live execution.
  void selectThread(String? id) {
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
    _draftModel = id;
    _publish();
  }

  /// Reserves the local slot before dispatch. Only a correlated event or a
  /// read after reconnect can establish what happened to an uncertain send.
  void submit(
    String text, {
    required String? threadId,
    required String? modelId,
    required List<Map<String, dynamic>>? input,
    required Map<String, dynamic>? skillSelection,
    required String privacyMode,
    required Map<String, dynamic> echo,
  }) {
    if (!_coordinator.isCurrent ||
        !_repository.isConnected ||
        !state.canSend ||
        (threadId != null && threadId != _selected)) {
      return;
    }
    final isNew = _selected == null;
    final id = _selected ?? _uuid.v4();
    final runId = _uuid.v4();
    final now = DateTime.now().millisecondsSinceEpoch;
    _selected = id;
    _draftModel = null;
    _runRows = const [];
    _creating[id] = runId;
    _patchThread(id, {
      if (_thread(id) == null) ...{'title': text, 'created_at': now},
      'active_run_id': runId,
      'latest_run_id': runId,
      'status': 'running',
      'updated_at': now,
      'model_id': ?modelId,
    });
    _coordinator.addLocal(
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
          ...echo,
        },
      ),
      newThread: isNew,
    );
    _publish();
    final scope = _scope;
    unawaited(() async {
      String? error;
      try {
        final sent = await _repository.createRun(
          text,
          threadId: id,
          runId: runId,
          input: input,
          skillSelection: skillSelection,
          privacyMode: privacyMode,
          modelId: modelId,
        );
        if (!sent) error = '未连接到 Agent Runtime（${_repository.agentUrl}）。';
      } catch (_) {
        error = '发送失败，请检查连接。';
      }
      if (error != null &&
          ref.mounted &&
          _scope == scope &&
          _coordinator.isCurrent &&
          _reject(id, runId, error)) {
        _publish();
      }
    }());
  }

  bool _reject(String id, String runId, String error) {
    if (_creating[id] != runId) return false;
    if (!_coordinator.discardUnseenRun(id, runId)) return false;
    _creating.remove(id);
    final row = _thread(id);
    final active = row?['active_run_id'] as String?;
    if (row == null || active == runId) {
      _patchThread(id, {'active_run_id': null, 'status': 'failed'});
    } else if (active != null) {
      // A list refresh may have discovered another run while we were pending.
      _coordinator.replayUnseen(id, active);
    }
    _coordinator.addLocal(
      ZoraEvent(
        eventId: _uuid.v4(),
        type: 'run.failed',
        runId: runId,
        threadId: id,
        seq: 0,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        source: 'system',
        scope: 'local',
        payload: {'status': 'failed', 'error': error},
      ),
    );
    return true;
  }
}
