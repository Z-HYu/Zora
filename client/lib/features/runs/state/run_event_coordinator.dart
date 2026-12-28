import 'dart:async';
import 'dart:collection';

import 'package:uuid/uuid.dart';

import '../../../agent_client/event_reducer.dart';
import '../../../agent_client/models.dart';
import '../../../agent_client/replay_protocol.dart';
import '../../../agent_client/run_operation.dart';
import '../../../app/runtime_events.dart';
import '../run_repository.dart';
import '../thread_timeline.dart';
import '../tool_presentation.dart';
import 'run_scheduling.dart';
import 'runs_snapshot.dart';
import 'workspace_models.dart';

/// The application-owned consumer of Runs events and read receipts.
///
/// Start once before connecting. Each accepted prefix updates the workspace
/// synchronously, then [publish] commits all affected slices together. Neither
/// a route change nor disposing a selector changes a cursor. [dispose] cancels
/// pending reads and subscriptions without closing the borrowed transport.
final class RunEventCoordinator {
  RunEventCoordinator({
    required this.repository,
    required this.source,
    required this.scheduleFrame,
    required this.budget,
    required this.isPinned,
    required this.workspaceIds,
    required this.summaryFor,
    required this.onAccepted,
    required this.onControl,
    required this.onMissingRun,
    required this.onScopeChanged,
    required this.onDisconnected,
    required this.onReconciled,
    required this.pendingFor,
    required this.onSavedInput,
    required this.publish,
    this.timeout = const Duration(seconds: 30),
  }) : _scope = repository.runScope;

  final RunRepository repository;
  final RuntimeEvents source;
  final RunFrameScheduler? scheduleFrame;
  final RunCacheBudget budget;
  final bool Function(String id) isPinned;
  Object? _scheduled;
  final Iterable<String> Function() workspaceIds;
  final RunSummary Function(String threadId) summaryFor;
  final void Function(ZoraEvent event, RunTimelineState run) onAccepted;
  final bool Function(ZoraEvent event) onControl;
  final bool Function(String threadId, String runId) onMissingRun;
  final void Function() onScopeChanged;
  final void Function() onDisconnected;
  final void Function(String runId) onReconciled;
  final RunOperation? Function(String id) pendingFor;
  final void Function(RunOperation op) onSavedInput;
  final void Function() publish;
  final Duration timeout;

  static const _uuid = Uuid();
  final _threads = <String, _ThreadSync>{};
  // Receipts carry run_id but no thread_id. Keep the mapping for exactly
  // the lifetime of the corresponding run stream.
  final _owners = <String, String>{};
  final _dirty = <String>{};
  final _removed = <String>{};
  final _checking = <String>{};
  String? _listRequest;
  String? _approvalRequest;
  Timer? _listTimer;
  Object _scope;
  StreamSubscription<ZoraEvent>? _events;
  StreamSubscription<bool>? _connections;
  bool _disposed = false;

  bool isRemoved(String id) => _removed.contains(id);
  bool get isCurrent => !_disposed && _scope == repository.runScope;

  void start() {
    if (_disposed || _events != null) return;
    _events = source.events.listen(_receive);
    _connections = source.connectionStatus.listen(_connection);
    if (repository.isConnected) _connection(true, initial: true);
  }

  // A locally reserved turn and the Runtime's current execution can differ.
  // Reconcile both cursors independently, even if their receipts arrive late.
  Set<String> _recoveryRuns(String id) {
    final pending = pendingFor(id);
    return {
      if (pending != null && pending.busy) pending.runId!,
      ?summaryFor(id).activeRunId,
    };
  }

  void _connection(bool connected, {bool initial = false}) {
    if (_disposed) return;
    if (_scope != repository.runScope) {
      _clear();
      _scope = repository.runScope;
      onScopeChanged();
    }
    if (connected) {
      // Only reconcile IDs known before this connection. A first local send
      // may still need its own replay receipt before it can be retried.
      _checking
        ..addAll(workspaceIds())
        ..addAll(_threads.keys)
        ..removeWhere((id) => _threads[id]?.localOnly == true);
      // The same run can gain saved messages while disconnected. Reload
      // opened histories once the new connection confirms their owners.
      for (final thread in _threads.values) {
        thread.reloadOnList =
            thread.timeline.pageState != HistoryPageState.initial;
      }
      fetchThreads();
      fetchApprovals();
      repository.fetchModels();
      for (final id in _threads.keys.toList()) {
        for (final run in _recoveryRuns(id)) {
          _replay(id, run);
        }
      }
    } else {
      onDisconnected();
      _approvalRequest = null;
      _cancelList();
      _checking.clear();
      for (final entry in _threads.entries) {
        final id = entry.key;
        final thread = entry.value;
        if (thread.history != null) {
          thread.history!.timer.cancel();
          thread.history = null;
          thread.timeline.pageState = HistoryPageState.failed;
        }
        final recovering = _recoveryRuns(id);
        for (final run in thread.runs.entries) {
          final sync = run.value;
          if (sync.error != null) continue;
          if (recovering.contains(run.key)) {
            sync.cancel();
            sync.stale = true;
          } else if (sync.page != null) {
            sync.fail('DISCONNECTED');
          }
        }
        _dirty.add(id);
      }
    }
    if (!initial || _dirty.isNotEmpty) publish();
  }

  // Only presentation deltas may wait for the next frame. User messages
  // confirm pending input, so they always reach the command tracker now.
  bool _canBatch(ZoraEvent event) => switch (event.type) {
    'message.delta' => event.payload is Map && event.payload['role'] != 'user',
    'reasoning.message.delta' || 'tool.args_delta' || 'activity.delta' => true,
    _ => false,
  };

  void _publishOnFrame() {
    final schedule = scheduleFrame;
    if (schedule == null) return publish();
    if (_scheduled != null) return;
    final token = _scheduled = Object();
    schedule(() {
      if (!isCurrent || !identical(token, _scheduled)) return;
      _scheduled = null;
      if (_dirty.isNotEmpty) publish();
    });
  }

  void _receive(ZoraEvent event) {
    if (!isCurrent) return;
    if (event.seq > 0) {
      final id = event.threadId;
      final runId = event.runId;
      if (id == null || runId == null || isRemoved(id)) return;
      final page = _threads[id]?.runs[runId]?.page;
      if (event.isReplay && (page == null || page.id != event.commandId)) {
        return;
      }
      if (_owners.putIfAbsent(runId, () => id) != id) return;
      final thread = _thread(id);
      final sync = thread.sync(runId);
      final timeline = thread.timeline;
      if (event.isReplay &&
          (event.seq < page!.from ||
              event.seq - page.from >= ReplayReceipt.maxPageSize ||
              (page.through != null && event.seq > page.through!))) {
        sync.fail('INVALID_REPLAY_RANGE');
      } else {
        thread.localOnly = false;
        // The timeline deduplicates live/replay overlap. Count the page's
        // own positions before that merge, including already-live events.
        if (event.isReplay) page!.sequences.add(event.seq);
        var changed = false;
        final hadGap = timeline.hasGap(runId);
        var batch = timeline.nextSeq(runId) > 1;
        for (final accepted in timeline.accept(event)) {
          changed = true;
          if (accepted.isReplay) thread.historyRevision++;
          if (accepted.seq == 1) sync.awaitingLifecycle = true;
          if (_canBatch(accepted)) continue;
          batch = false;
          final run = timeline.run(runId)!;
          if (run.runStatus != null) sync.awaitingLifecycle = false;
          onAccepted(accepted, run);
          if (!accepted.isReplay) {
            if (accepted.type == 'tool.requested' &&
                accepted.payload is Map &&
                ToolPresentation.forName(accepted.payload['tool_name']) ==
                    ToolPresentation.imageGeneration) {
              thread.latestLiveTool = accepted;
            }
            if (accepted.type.startsWith('run.') && run.isTerminal) {
              thread.latestLiveTerminal = accepted;
            }
          }
          // The Runtime commits the input with run.started. A cancellation
          // can preempt its first delta even when another device submitted it.
          if (accepted.type == 'run.cancelled' &&
              timeline.pageState != HistoryPageState.initial &&
              run.events.first.type == 'run.started' &&
              !run.events.any(
                (event) =>
                    event.type == 'message.delta' &&
                    event.payload['role'] == 'user',
              ) &&
              !timeline.hasSavedInput(runId)) {
            refreshHistory(id);
          }
        }
        final error = timeline.syncError(runId);
        if (error != null) {
          sync.fail(error);
        } else {
          final gap = timeline.hasGap(runId);
          if (gap && sync.page == null) _replay(id, runId);
          // Starting or closing a gap is observable. While replay catches up
          // to an already buffered live tail, only the accepted prefix matters.
          if (hadGap == gap && identical(page, sync.page)) {
            if (!changed) return;
            if (batch) {
              _dirty.add(id);
              return _publishOnFrame();
            }
          }
        }
      }
      _dirty.add(id);
    } else {
      if (event.seq != 0 || event.isReplay || event.payload is! Map) return;
      final payload = event.payload as Map;
      final rejected =
          event.type == 'error' || event.type == 'device.command_rejected';
      if (event.type == 'approval.list_response') {
        final command = payload['command_id'];
        if (command != null && command != _approvalRequest) return;
        _approvalRequest = null;
      }
      if (event.type == 'thread.list_response' ||
          (rejected && payload['command_type'] == 'thread.list')) {
        final command = payload['command_id'];
        if (command == null ? _checking.isNotEmpty : command != _listRequest) {
          return;
        }
        final rows = payload['threads'];
        if (rejected ||
            rows is! List ||
            rows.any(
              (row) =>
                  row is! Map ||
                  row['id'] is! String ||
                  (row['id'] as String).isEmpty,
            )) {
          _failList();
          return;
        }
        _cancelList();
      }
      if (event.type == 'events.replay_response') {
        if (!_receipt(payload)) return;
      } else if (event.type == 'thread.messages_response' ||
          (rejected && payload['command_type'] == 'thread.messages')) {
        if (!_historyResponse(
          payload,
          event.type == 'thread.messages_response',
        )) {
          return;
        }
      } else if (!onControl(event)) {
        return;
      }
    }
    publish();
  }

  _ThreadSync _thread(String id) => _threads.putIfAbsent(id, _ThreadSync.new);

  /// Select history once. Active streams can arrive before their saved rows.
  void open(String id) {
    if (isRemoved(id)) return;
    final thread = _thread(id);
    // The insertion order of this map is the recency order. Live background
    // traffic does not take priority over conversations the user has opened.
    _threads.remove(id);
    _threads[id] = thread;
    if (thread.timeline.pageState == HistoryPageState.initial) {
      _load(id, thread);
    }
    _dirty.add(id);
  }

  void replayUnseen(String id, String runId) {
    if (isRemoved(id)) return;
    final thread = _thread(id);
    if (thread.timeline.nextSeq(runId) == 1 &&
        thread.runs[runId]?.through == null) {
      _replay(id, runId);
    }
  }

  /// Retires a rejected creation's reconnect read, including its timeout.
  /// Even a buffered event is evidence that the Runtime knows about this run.
  /// Returns false if the thread is gone or the run still needs reconciliation.
  bool discardUnseenRun(String id, String runId) {
    final thread = _threads[id];
    if (thread == null ||
        thread.timeline.run(runId) != null ||
        thread.timeline.hasGap(runId)) {
      return false;
    }
    thread.runs.remove(runId)?.cancel();
    if (_owners[runId] == id) _owners.remove(runId);
    _dirty.add(id);
    return true;
  }

  /// Only the latest pending-approval snapshot can complete this refresh.
  void fetchApprovals() {
    if (!isCurrent || !repository.isConnected) return;
    _approvalRequest = _uuid.v4();
    repository.fetchPendingApprovals(commandId: _approvalRequest);
  }

  /// Reconcile the effect of a write with reads only. Missing threads are
  /// meaningful only when checking a previously confirmed deletion target.
  void reconcile(RunOperation op) {
    if (!isCurrent || !repository.isConnected) return;
    if (op.commandType == 'thread.delete') _checking.add(op.threadId);
    if (op.approvalId != null) fetchApprovals();
    if (op.runId case final String run) {
      _replay(op.threadId, run);
    }
    fetchThreads();
  }

  /// Requests a complete sidebar snapshot. A reconnect keeps old threads
  /// read-only until the matching response confirms which ones still exist.
  void fetchThreads() {
    if (!isCurrent || !repository.isConnected) return;
    _cancelList();
    _listRequest = _uuid.v4();
    if (_checking.isNotEmpty) {
      _dirty.addAll(_checking);
      _listTimer = Timer(timeout, _failList);
    }
    repository.fetchThreads(commandId: _listRequest);
  }

  void _cancelList() {
    _listTimer?.cancel();
    _listTimer = null;
    _listRequest = null;
  }

  void _failList() {
    _cancelList();
    if (!isCurrent || _checking.isEmpty) return;
    _dirty.addAll(_checking);
    publish();
  }

  /// Confirms listed conversations and returns those deleted while offline.
  /// The Runtime's thread.list query is complete and unpaginated.
  Set<String> reconcileThreads(List<Map<String, dynamic>> rows) {
    for (final row in rows) {
      final id = row['id'] as String;
      _checking.remove(id);
      final thread = _threads[id];
      if (thread == null) continue;
      thread.localOnly = false;
      if (!thread.reloadOnList) continue;
      thread.reloadOnList = false;

      final current = summaryFor(id);
      final listed = RunSummary(row);
      final latest = current.isNewerThan(listed) ? current : listed;
      final active = latest.activeRunId;
      if (active != null) replayUnseen(id, active);
      // Capture the boundary before the request. A new turn can arrive
      // while the message page is in flight and must remain visible.
      final latestSeq = latest.runSeq ?? current.runSeq ?? 0;
      thread.replaceThrough = active != null && latestSeq > 0
          ? latestSeq - 1
          : latestSeq;
      refreshHistory(id);
    }
    final missing = _checking.toSet();
    _checking.clear();
    _dirty.addAll(_threads.keys);
    return missing;
  }

  /// Confirmed deletion invalidates in-flight commands and late live events.
  void remove(String id) {
    _removed.add(id);
    _checking.remove(id);
    _release(id);
    _dirty.add(id);
  }

  // Evicting a cold timeline drops its read cursors and receipt ownership
  // together. Only confirmed deletion is permitted to install a tombstone.
  void _release(String id) {
    final thread = _threads.remove(id);
    if (thread != null) {
      for (final runId in thread.runs.keys) {
        if (_owners[runId] == id) _owners.remove(runId);
      }
      thread.dispose();
    }
  }

  /// Invalidate a presentation slice without injecting an event or sequence.
  void refreshTurn(String id, {bool newThread = false}) {
    final thread = _thread(id);
    if (newThread) {
      thread.localOnly = true;
      thread.timeline.pageState = HistoryPageState.loaded;
    }
    _dirty.add(id);
  }

  /// Read the newest page after reconnect or interrupted input delivery.
  /// Superseded reads cannot advance either history or replay.
  void refreshHistory(String id) {
    final thread = _threads[id];
    if (thread == null ||
        (thread.reloadOnList && _checking.contains(id)) ||
        (thread.refreshing && thread.history != null)) {
      return;
    }
    thread.history?.timer.cancel();
    thread.history = null;
    thread.refreshing = true;
    _load(id, thread);
  }

  void loadOlder(String id) {
    final thread = _threads[id];
    if (thread == null ||
        thread.reloadOnList ||
        thread.timeline.beforeId == null ||
        thread.timeline.pageState != HistoryPageState.loaded) {
      return;
    }
    _load(id, thread);
    publish();
  }

  /// Retry failed reads only. No retry path resubmits a user turn.
  void retry(String id) {
    final thread = _threads[id];
    if (thread == null || !isCurrent || !repository.isConnected) return;
    if (_checking.contains(id) && _listRequest == null) fetchThreads();
    if (!thread.reloadOnList &&
        thread.timeline.pageState == HistoryPageState.failed) {
      _load(id, thread);
    }
    for (final entry in thread.runs.entries.toList()) {
      if (entry.value.error == null) continue;
      entry.value.error = null;
      thread.timeline.resetSyncError(entry.key);
      _replay(id, entry.key);
    }
    if (_dirty.isNotEmpty) publish();
  }

  void _load(String id, _ThreadSync thread) {
    _dirty.add(id);
    final timeline = thread.timeline;
    if (!repository.isConnected || !isCurrent) {
      timeline.pageState = HistoryPageState.failed;
      return;
    }
    timeline.pageState = HistoryPageState.loading;
    final commandId = _uuid.v4();
    thread.history = (
      id: commandId,
      timer: Timer(timeout, () {
        if (!isCurrent || thread.history?.id != commandId) return;
        thread.history = null;
        timeline.pageState = HistoryPageState.failed;
        _dirty.add(id);
        publish();
      }),
    );
    repository.fetchThreadMessages(
      id,
      beforeId: thread.refreshing ? null : timeline.beforeId,
      commandId: commandId,
    );
  }

  bool _historyResponse(Map payload, bool success) {
    final id = payload['thread_id'];
    if (id is! String) return false;
    final thread = _threads[id];
    if (thread == null ||
        thread.history == null ||
        thread.history!.id != payload['command_id']) {
      return false;
    }
    thread.history!.timer.cancel();
    thread.history = null;
    final timeline = thread.timeline;
    timeline.pageState = HistoryPageState.failed;
    if (success) {
      try {
        final before = payload['next_before_id'];
        final more = payload['has_more'];
        if (more == false ||
            (more == true &&
                before is String &&
                before.isNotEmpty &&
                (thread.refreshing || before != timeline.beforeId))) {
          timeline.addPage(
            id,
            payload,
            refresh: thread.refreshing,
            replaceThrough: thread.replaceThrough,
          );
          thread.historyRevision++;
          thread.refreshing = false;
          thread.replaceThrough = null;
          final op = pendingFor(id);
          if (op != null && timeline.hasSavedInput(op.runId!)) onSavedInput(op);
        }
      } on FormatException {
        // A corrupt message remains retryable at the original cursor.
      } on TypeError {
        // A malformed page cannot establish history readiness.
      }
    }
    _dirty.add(id);
    return true;
  }

  void _replay(String id, String runId, {int? from, int? through}) {
    if (!isCurrent || !repository.isConnected) return;
    final thread = _thread(id);
    final sync = thread.sync(runId);
    if (sync.page != null || sync.error != null) return;
    final start = from ?? thread.timeline.nextSeq(runId);
    final commandId = _uuid.v4();
    _dirty.add(id);
    if (_owners.putIfAbsent(runId, () => id) != id) {
      sync.fail('RUN_OWNER_CONFLICT');
      return;
    }
    sync.stale = false;
    sync.through = through;
    sync.page = (
      id: commandId,
      from: start,
      through: through,
      sequences: <int>{},
      timer: Timer(timeout, () {
        if (!isCurrent || sync.page?.id != commandId) return;
        sync.fail('TIMEOUT');
        _dirty.add(id);
        publish();
      }),
    );
    repository.replayRun(
      runId,
      commandId: commandId,
      fromSeq: start,
      throughSeq: through,
    );
  }

  bool _receipt(Map payload) {
    final runId = payload['run_id'];
    final id = _owners[runId];
    if (runId is! String || id == null) return false;
    final thread = _threads[id];
    final sync = thread?.runs[runId];
    final page = sync?.page;
    if (thread == null ||
        sync == null ||
        page == null ||
        page.id != payload['command_id']) {
      return false;
    }
    sync.cancel();
    _dirty.add(id);
    final receipt = ReplayReceipt.parse(
      payload,
      fromSeq: page.from,
      throughSeq: page.through,
      nextSeq: thread.timeline.nextSeq(runId),
      replaySequences: page.sequences,
    );
    final error = receipt.errorCode;
    if (error != null) {
      if (error == 'RUN_NOT_FOUND' && onMissingRun(id, runId)) return true;
      sync.fail(error);
    } else if (receipt.nextFromSeq != null) {
      _replay(
        id,
        runId,
        from: receipt.nextFromSeq,
        through: receipt.throughSeq,
      );
    } else if (thread.timeline.hasGap(runId)) {
      // Live traffic may expose a new gap beyond this fixed snapshot. Start
      // a separate read only after progress, so an empty page cannot loop.
      if (thread.timeline.nextSeq(runId) > page.from) {
        _replay(id, runId);
      } else {
        sync.fail('HISTORY_GAP');
      }
    } else {
      sync.through = receipt.throughSeq;
      onReconciled(runId);
    }
    return true;
  }

  /// Reuse unaffected timeline identities and publish only immutable values.
  Map<String, ThreadSnapshot> project(Map<String, ThreadSnapshot> previous) {
    final next = _dirty.isEmpty ? previous : {...previous};
    for (final id in _dirty) {
      final thread = _threads[id];
      if (thread == null) {
        next.remove(id);
        continue;
      }
      final row = summaryFor(id);
      final timeline = thread.timeline;
      next[id] = ThreadSnapshot(
        latestLiveTool: thread.latestLiveTool,
        latestLiveTerminal: thread.latestLiveTerminal,
        historyRevision: thread.historyRevision,
        timeline: timeline.stateFor(
          activeRunId: row.activeRunId,
          pendingTurn: pendingFor(id),
          latestRunId: row.latestRunId,
          status: row.label,
        ),
        history: timeline.pageState,
        listCheck: !_checking.contains(id)
            ? ThreadListCheck.idle
            : _listRequest == null
            ? ThreadListCheck.failed
            : ThreadListCheck.pending,
        hasOlder: timeline.beforeId != null,
        localOnly: thread.localOnly,
        runs: UnmodifiableMapView({
          for (final entry in thread.runs.entries)
            entry.key: entry.value.snapshot(timeline.nextSeq(entry.key) - 1),
        }),
      );
    }
    _dirty.clear();
    final cold = _coldThreads(next);
    if (cold.isEmpty && identical(next, previous)) return previous;
    final retained = identical(next, previous) ? {...next} : next;
    for (final id in cold) {
      _release(id);
      retained.remove(id);
    }
    return UnmodifiableMapView(retained);
  }

  List<String> _coldThreads(Map<String, ThreadSnapshot> snapshots) {
    var events = 0;
    var bytes = 0;
    final candidates = <String>[];
    for (final entry in _threads.entries) {
      final id = entry.key;
      final thread = entry.value;
      final snapshot = snapshots[id];
      if (snapshot == null ||
          isPinned(id) ||
          _checking.contains(id) ||
          thread.history != null ||
          thread.reloadOnList ||
          thread.runs.values.any(
            (sync) => sync.page != null || sync.stale || sync.awaitingLifecycle,
          ) ||
          snapshot.timeline.pendingApprovals.isNotEmpty ||
          snapshot.timeline.activeRunId != null ||
          summaryFor(id).activeRunId != null) {
        continue;
      }
      candidates.add(id);
      events += thread.timeline.eventCount;
      bytes += thread.timeline.estimatedBytes;
    }
    var count = 0;
    while (count < candidates.length &&
        (candidates.length - count > budget.threads ||
            events > budget.events ||
            bytes > budget.bytes)) {
      final timeline = _threads[candidates[count++]]!.timeline;
      events -= timeline.eventCount;
      bytes -= timeline.estimatedBytes;
    }
    return candidates.take(count).toList();
  }

  void _clear() {
    _scheduled = null;
    for (final thread in _threads.values) {
      thread.dispose();
    }
    _threads.clear();
    _owners.clear();
    _removed.clear();
    _approvalRequest = null;
    _cancelList();
    _checking.clear();
    _dirty.clear();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _events?.cancel();
    _connections?.cancel();
    _clear();
  }
}

final class _ThreadSync {
  final timeline = ThreadTimeline(const EventReducer());
  ZoraEvent? latestLiveTool;
  ZoraEvent? latestLiveTerminal;
  int historyRevision = 0;
  bool reloadOnList = false;
  int? replaceThrough;
  bool localOnly = false;
  bool refreshing = false;
  final runs = <String, _RunSync>{};
  ({String id, Timer timer})? history;

  _RunSync sync(String id) => runs.putIfAbsent(id, _RunSync.new);

  void dispose() {
    history?.timer.cancel();
    for (final run in runs.values) {
      run.cancel();
    }
  }
}

final class _RunSync {
  ({String id, int from, int? through, Set<int> sequences, Timer timer})? page;
  String? error;
  int? through;
  bool stale = false;
  bool awaitingLifecycle = false;

  void cancel() {
    page?.timer.cancel();
    page = null;
  }

  void fail(String code) {
    cancel();
    error = code;
  }

  RunSyncState snapshot(int cursor) => (
    phase: error != null
        ? RunSyncPhase.failed
        : stale
        ? RunSyncPhase.stale
        : page != null
        ? RunSyncPhase.replaying
        : through != null
        ? RunSyncPhase.ready
        : RunSyncPhase.live,
    cursor: cursor,
    throughSeq: through,
    errorCode: error,
  );
}
