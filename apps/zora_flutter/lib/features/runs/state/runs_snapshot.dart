import '../../../agent_client/event_reducer.dart';
import '../../../agent_client/run_operation.dart';
import '../../../agent_client/models.dart';
import '../thread_timeline.dart';

/// A contiguous live stream need not have a confirmed replay boundary.
enum RunSyncPhase { live, replaying, ready, stale, failed }

/// Whether a cached thread still needs confirmation after reconnecting.
enum ThreadListCheck { idle, pending, failed }

/// Sync metadata for one run. A zero cursor means no durable event was applied.
typedef RunSyncState = ({
  RunSyncPhase phase,
  int cursor,
  int? throughSeq,
  String? errorCode,
});

/// A published thread and its independently confirmed run streams.
final class ThreadSnapshot {
  const ThreadSnapshot({
    required this.timeline,
    required this.history,
    required this.listCheck,
    required this.hasOlder,
    required this.localOnly,
    required this.runs,
    this.latestLiveTool,
    this.latestLiveTerminal,
    this.historyRevision = 0,
  });

  /// Live-only effects survive intervening history pages and never originate
  /// from replay. A newly mounted consumer establishes its own baseline.
  final ZoraEvent? latestLiveTool;
  final ZoraEvent? latestLiveTerminal;
  final int historyRevision;
  final RunTimelineState timeline;
  final HistoryPageState history;
  final ThreadListCheck listCheck;
  final bool hasOlder;
  final bool localOnly;
  final Map<String, RunSyncState> runs;

  /// No remote deletion target exists until the Runtime sees the first turn.
  /// A failed first turn can still be discarded locally.
  bool get awaitingCreation => localOnly && timeline.pendingTurn?.busy == true;

  bool get canRetry =>
      listCheck == ThreadListCheck.failed ||
      history == HistoryPageState.failed ||
      runs.values.any((run) => run.phase == RunSyncPhase.failed);

  bool get canSend =>
      listCheck == ThreadListCheck.idle &&
      history == HistoryPageState.loaded &&
      timeline.activeRunId == null &&
      timeline.pendingTurn?.busy != true &&
      runs.values.every(
        (run) =>
            run.phase == RunSyncPhase.live || run.phase == RunSyncPhase.ready,
      );
}

/// Application projection published atomically by the Runs notifier.
///
/// Scope is an opaque local generation, never a URL, token or device secret.
/// Snapshots retain immutable slices, so an old reader cannot observe a later
/// update through a shared collection.
final class RunsSnapshot {
  const RunsSnapshot({
    this.scope = 0,
    this.connected = false,
    this.workspace = const WorkspaceEventState(),
    this.byThread = const {},
    this.operations = const {},
    this.selectedThreadId,
    this.draftModelId,
    this.runRows = const [],
  });

  final int scope;
  final bool connected;
  final WorkspaceEventState workspace;
  final Map<String, ThreadSnapshot> byThread;
  final Map<String, RunOperation> operations;

  /// Check the exact command target, independent of workspace selection.
  bool isBusy(String commandType, String targetId) => operations.values.any(
    (op) => op.commandType == commandType && op.targetId == targetId && op.busy,
  );
  final String? selectedThreadId;
  final String? draftModelId;
  final List<Map<String, dynamic>> runRows;

  RunTimelineState timelineFor(String threadId) =>
      byThread[threadId]?.timeline ?? const RunTimelineState();

  bool get canSend =>
      connected &&
      (selectedThreadId == null ||
          (byThread[selectedThreadId]?.canSend == true &&
              !isBusy('thread.delete', selectedThreadId!)));
}
