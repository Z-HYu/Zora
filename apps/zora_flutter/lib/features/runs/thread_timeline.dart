import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../agent_client/event_reducer.dart';
import '../../agent_client/models.dart';

/// One conversation's message pages and run streams, owned by RunViewModel.
///
/// Only contiguous server events advance replay cursors. History and local
/// echoes participate in presentation without consuming event sequences.
class ThreadTimeline {
  ThreadTimeline(this._reducer);

  final EventReducer _reducer;
  final _history = <ZoraEvent>[];
  final _runs = <String, RunTimelineState>{};
  final _next = <String, int>{};
  final _waiting = <String, Map<int, ZoraEvent>>{};
  RunTimelineState? _local;
  RunTimelineState? _combined;
  bool requested = false;
  bool loading = false;
  bool loadingOlder = false;
  String? beforeId;

  /// Reload the latest page after reconnect. Keep visible history until its reply.
  void resetPageRequest() {
    requested = false;
    loading = false;
    loadingOlder = false;
  }

  /// First unobserved sequence. A new run always starts at one.
  int nextSeq(String runId) => _next[runId] ?? 1;

  bool hasGap(String runId) => _waiting[runId]?.isNotEmpty == true;
  RunTimelineState? run(String runId) => _runs[runId];

  /// The single pending submission has no server position until confirmed.
  void addLocal(ZoraEvent event) {
    final state = _local?.displayRunId == event.runId
        ? _local!
        : const RunTimelineState();
    _local = _reducer.reduceTimeline(state, event) ?? state;
    _combined = null;
  }

  /// Yields only newly contiguous events, including buffered live events that
  /// a replay page unblocks. Side effects are dispatched by the owner.
  Iterable<ZoraEvent> accept(ZoraEvent event) sync* {
    final runId = event.runId!;
    var next = nextSeq(runId);
    if (event.seq < next ||
        _runs[runId]?.seenEventIds.contains(event.eventId) == true) {
      return;
    }
    final waiting = _waiting.putIfAbsent(runId, () => {});
    waiting.putIfAbsent(event.seq, () => event);
    while (waiting.containsKey(next)) {
      final e = waiting.remove(next)!;
      final state = _runs[runId] ?? const RunTimelineState();
      final reduced = _reducer.reduceTimeline(state, e);
      if (reduced == null) break;
      if (_local?.displayRunId == runId &&
          e.type == 'message.started' &&
          e.payload['role'] == 'user') {
        _local = null;
      }
      _runs[runId] = reduced;
      _next[runId] = ++next;
      _combined = null;
      yield e;
    }
  }

  /// Keep the server's within-run page order, including across page boundaries.
  void addPage(String threadId, Map payload) {
    final page = <ZoraEvent>[];
    final ids = <String>{};
    for (final row in (payload['messages'] as List).whereType<Map>()) {
      if (row['thread_id'] != threadId) continue;
      final id = row['id'] as String;
      if (!ids.add(id)) continue;
      final runId = row['run_id'] as String;
      final content =
          jsonDecode(row['content_json'] as String) as Map<String, dynamic>;
      final role = row['role'] as String;
      final isTool = role == 'tool';
      // The user row commits with run.started, before message.started.
      if (role == 'user' && _local?.displayRunId == runId) _local = null;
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
          payload: {
            ...content,
            'message_id': id,
            'role': role,
            if (isTool)
              'result': content['result'] ?? content['text']
            else
              'delta': content['text'],
          },
        ),
      );
    }
    // An overlapping refresh replaces the newest range and retains the cursor
    // for earlier pages. A disjoint refresh starts a new paginated range.
    final overlaps =
        !loadingOlder &&
        _history.any((row) => ids.contains(row.payload['message_id']));
    if (loadingOlder || overlaps) {
      _history.removeWhere((row) => ids.contains(row.payload['message_id']));
    } else {
      _history.clear();
    }
    _history.insertAll(loadingOlder ? 0 : _history.length, page);
    if (!overlaps) {
      beforeId = payload['has_more'] == true
          ? payload['next_before_id'] as String?
          : null;
    }
    loading = false;
    loadingOlder = false;
    _combined = null;
  }

  /// A thread-list refresh can change the active run without adding events.
  RunTimelineState stateFor({
    required String? activeRunId,
    required String? latestRunId,
    required String? status,
  }) {
    final displayRunId = activeRunId ?? latestRunId;
    final active = _runs[activeRunId];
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
      runOrder[entry.key] = entry.value.events.first.runSeq!;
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
      final stream = _runs[runId];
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
      events: events,
      messages: messages,
      reasoning: reasoning,
      toolArgs: toolArgs,
      pendingApprovals: _runs[displayRunId]?.pendingApprovals ?? const {},
      seenEventIds: seen,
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
