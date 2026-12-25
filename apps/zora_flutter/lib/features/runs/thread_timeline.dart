import 'dart:collection';
import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../agent_client/event_reducer.dart';
import '../../agent_client/models.dart';
import 'immutable_json.dart';

/// State of the current history page. A failed request keeps its cursor.
enum HistoryPageState { initial, loading, loaded, failed }

/// One conversation's message pages and run streams, owned by the coordinator.
///
/// Only contiguous server events advance replay cursors. History and local
/// echoes participate in presentation without consuming event sequences.
class ThreadTimeline {
  ThreadTimeline(this._reducer, {this.maxBufferedEvents = 1000})
    : assert(maxBufferedEvents > 0);

  /// Per-run limit on out-of-order events, defaulting to one maximum V2 page.
  final int maxBufferedEvents;
  final EventReducer _reducer;
  final _history = <ZoraEvent>[];
  final _runs = <String, _RunStream>{};
  RunTimelineState? _local;
  RunTimelineState? _combined;
  HistoryPageState pageState = HistoryPageState.initial;
  String? beforeId;

  /// Last confirmed sequence per observed run. A buffered-only run is at zero.
  Map<String, int> get cursors => UnmodifiableMapView({
    for (final entry in _runs.entries) entry.key: entry.value.cursor,
  });

  /// First unobserved sequence. A new run always starts at one.
  int nextSeq(String runId) => (_runs[runId]?.cursor ?? 0) + 1;

  bool hasGap(String runId) => _runs[runId]?.waiting.isNotEmpty == true;

  RunTimelineState? run(String runId) => _runs[runId]?.state;

  /// A local protocol fault blocks this run until an explicit retry.
  String? syncError(String runId) => _runs[runId]?.error;

  /// Discard unverified events after a conflict, retaining the confirmed prefix.
  void resetSyncError(String runId) {
    final stream = _runs[runId];
    if (stream == null || stream.error == null) return;
    stream.error = null;
    stream.waiting.clear();
    stream.waitingIds.clear();
  }

  /// The single pending submission has no server position until confirmed.
  void addLocal(ZoraEvent event) {
    final state = _local?.displayRunId == event.runId
        ? _local!
        : const RunTimelineState();
    _local = _reducer.reduceTimeline(state, _snapshot(event)) ?? state;
    _combined = null;
  }

  /// Yields only newly contiguous events, including buffered live events that
  /// a replay page unblocks. Side effects are dispatched by the owner.
  Iterable<ZoraEvent> accept(ZoraEvent event) sync* {
    final runId = event.runId;
    if (runId == null || event.seq < 1) return;
    final stream = _runs.putIfAbsent(runId, _RunStream.new);
    for (final accepted in stream.accept(event, _reducer, maxBufferedEvents)) {
      if (_local?.displayRunId == runId &&
          accepted.type == 'message.started' &&
          accepted.payload['role'] == 'user') {
        _local = null;
      }
      _combined = null;
      yield accepted;
    }
  }

  /// Keep the server's within-run page order, including across page boundaries.
  void addPage(String threadId, Map payload) {
    final page = <ZoraEvent>[];
    final ids = <String>{};
    final rows = payload['messages'] as List;
    if (payload['has_more'] == true && rows.isEmpty) {
      throw const FormatException('Empty history page cannot advance');
    }
    for (final row in rows) {
      if (row is! Map || row['thread_id'] != threadId) {
        throw const FormatException('Invalid history row owner');
      }
      final id = row['id'] as String;
      if (!ids.add(id)) continue;
      final runId = row['run_id'] as String;
      final content =
          jsonDecode(row['content_json'] as String) as Map<String, dynamic>;
      final role = row['role'] as String;
      final isTool = role == 'tool';
      if (id.isEmpty ||
          runId.isEmpty ||
          (row['run_seq'] as int) < 1 ||
          (!isTool && content['text'] is! String)) {
        throw const FormatException('Invalid saved message');
      }
      page.add(
        ZoraEvent(
          eventId: const Uuid().v4(),
          type: isTool ? 'tool.${content['tool_status']}' : 'message.completed',
          runId: runId,
          runSeq: row['run_seq'] as int,
          threadId: threadId,
          seq: 0,
          isReplay: true,
          createdAt: row['created_at'] as int,
          source: role,
          scope: content['remote'] == true ? 'remote' : 'local',
          payload: freezeRow({
            ...content,
            'message_id': id,
            'role': role,
            if (isTool)
              'result': content['result'] ?? content['text']
            else
              'delta': content['text'],
          }),
        ),
      );
    }
    _history.removeWhere((row) => ids.contains(row.payload['message_id']));
    _history.insertAll(0, page);
    beforeId = payload['has_more'] == true
        ? payload['next_before_id'] as String?
        : null;
    pageState = HistoryPageState.loaded;
    _combined = null;
  }

  /// A thread-list refresh can change the active run without adding events.
  RunTimelineState stateFor({
    required String? activeRunId,
    required String? latestRunId,
    required String? status,
  }) {
    final displayRunId = activeRunId ?? latestRunId;
    final active = _runs[activeRunId]?.state;
    if (active != null &&
        _runs.length == 1 &&
        _history.isEmpty &&
        _local == null &&
        active.runStatus != null) {
      return active;
    }
    final runStatus = active?.runStatus ?? status;
    final cached = _combined;
    if (cached != null &&
        cached.activeRunId == activeRunId &&
        cached.displayRunId == displayRunId &&
        cached.runStatus == runStatus) {
      return cached;
    }
    return _combined = _combine(activeRunId, displayRunId, runStatus);
  }

  RunTimelineState _combine(
    String? activeRunId,
    String? displayRunId,
    String? status,
  ) {
    final grouped = <String, List<ZoraEvent>>{};
    final runOrder = <String, int>{};
    for (final row in _history) {
      grouped.putIfAbsent(row.runId!, () => []).add(row);
      runOrder[row.runId!] = row.runSeq!;
    }
    for (final entry in _runs.entries) {
      final state = entry.value.state;
      if (state != null) runOrder[entry.key] = state.events.first.runSeq!;
    }
    final runIds = runOrder.keys.toList()
      ..sort((a, b) => runOrder[a]!.compareTo(runOrder[b]!));

    final events = <ZoraEvent>[];
    final messages = <String, String>{};
    final reasoning = <String, String>{};
    final toolArgs = <String, String>{};
    final seen = <String>{};
    final local = _local;
    for (final runId in runIds) {
      final stream = _runs[runId]?.state;
      final rows = grouped[runId] ?? const <ZoraEvent>[];
      if (local?.displayRunId == runId) {
        events.addAll(local!.events);
        messages.addAll(local.messages);
      }
      for (final row in rows) {
        if (row.type == 'message.completed') {
          messages[row.payload['message_id'] as String] =
              row.payload['delta'] as String;
        }
      }
      if (stream == null) {
        events.addAll(rows);
        continue;
      }
      events.addAll(_mergeMessages(rows, stream.events));
      stream.messages.forEach(
        (id, text) => messages.putIfAbsent(id, () => text),
      );
      reasoning.addAll(stream.reasoning);
      toolArgs.addAll(stream.toolArgs);
      seen.addAll(stream.seenEventIds);
    }
    // Unacknowledged input and local dispatch errors are UI-only.
    if (local != null && !runOrder.containsKey(local.displayRunId)) {
      events.addAll(local.events);
      messages.addAll(local.messages);
    }
    return RunTimelineState(
      activeRunId: activeRunId,
      displayRunId: displayRunId,
      events: UnmodifiableListView(events),
      messages: UnmodifiableMapView(messages),
      reasoning: UnmodifiableMapView(reasoning),
      toolArgs: UnmodifiableMapView(toolArgs),
      pendingApprovals:
          _runs[displayRunId]?.state?.pendingApprovals ?? const {},
      seenEventIds: UnmodifiableSetView(seen),
      runStatus: status,
      isTerminal: activeRunId == null && events.isNotEmpty,
    );
  }

  /// Match snapshots to real completions, retaining the full ordered event
  /// stream (including tool results) and filling in messages missing from it.
  Iterable<ZoraEvent> _mergeMessages(
    List<ZoraEvent> rows,
    List<ZoraEvent> stream,
  ) sync* {
    if (rows.isEmpty) {
      yield* stream;
      return;
    }
    final positions = <String, int>{
      for (var i = 0; i < rows.length; i++)
        rows[i].payload['message_id'] as String: i,
    };
    var nextRow = 0;
    var nextEvent = 0;
    var committed = 0;
    for (var i = 0; i < stream.length; i++) {
      final event = stream[i];
      if (event.type == 'message.completed' ||
          event.type == 'tool.completed' ||
          event.type == 'tool.failed' ||
          event.type == 'tool.denied') {
        final index = positions[event.payload['message_id']];
        if (index != null && index >= nextRow) {
          yield* stream.getRange(nextEvent, committed);
          yield* rows.getRange(nextRow, index);
          nextEvent = committed;
          nextRow = index + 1;
        }
        committed = i + 1;
      } else if (event.type == 'run.started' ||
          event.type.startsWith('tool.')) {
        // A persisted tool result must follow its replayed request/progress.
        committed = i + 1;
      }
    }
    // A recent page may start beyond the replay prefix. Keep earlier completed
    // messages first, then the saved rows, then any still-streaming text.
    yield* stream.getRange(nextEvent, committed);
    yield* rows.skip(nextRow);
    yield* stream.skip(committed);
  }
}

/// The run's event list contains exactly one event for each committed sequence
/// starting at one. History rows and local echoes never enter this list.
class _RunStream {
  RunTimelineState? state;
  final waiting = <int, ZoraEvent>{};
  final waitingIds = <String>{};
  String? error;

  int get cursor => state?.events.length ?? 0;

  Iterable<ZoraEvent> accept(
    ZoraEvent event,
    EventReducer reducer,
    int limit,
  ) sync* {
    if (error != null) return;
    final known = event.seq <= cursor
        ? state!.events[event.seq - 1]
        : waiting[event.seq];
    if (known != null) {
      if (known.eventId != event.eventId) error = 'SEQUENCE_CONFLICT';
      return;
    }
    if (state?.seenEventIds.contains(event.eventId) == true ||
        waitingIds.contains(event.eventId)) {
      error = 'EVENT_ID_CONFLICT';
      return;
    }
    if (event.seq > cursor + 1) {
      if (waiting.length >= limit) {
        error = 'BUFFER_OVERFLOW';
        return;
      }
      waiting[event.seq] = _snapshot(event);
      waitingIds.add(event.eventId);
      return;
    }

    ZoraEvent? next = _snapshot(event);
    while (next != null) {
      // Both committed and buffered event IDs were checked before insertion.
      state = reducer.reduceTimeline(state ?? const RunTimelineState(), next)!;
      yield next;
      next = waiting.remove(cursor + 1);
      if (next != null) waitingIds.remove(next.eventId);
    }
  }
}

// Keep the envelope typed on the streaming path. Only the payload may contain
// mutable data owned by another subscriber or the caller.
ZoraEvent _snapshot(ZoraEvent event) => ZoraEvent(
  eventId: event.eventId,
  type: event.type,
  runId: event.runId,
  threadId: event.threadId,
  runSeq: event.runSeq,
  seq: event.seq,
  createdAt: event.createdAt,
  source: event.source,
  scope: event.scope,
  traceId: event.traceId,
  parentEventId: event.parentEventId,
  commandId: event.commandId,
  isReplay: event.isReplay,
  payload: freezeJson(event.payload),
);
