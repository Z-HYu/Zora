import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../agent_client/event_reducer.dart';
import '../../agent_client/models.dart';

/// One conversation's message pages and run streams, owned by RunViewModel.
///
/// Snapshot rows carry no sequence and never advance a replay cursor. A run's
/// ordered stream replaces its snapshots, so a late page cannot double text.
class ThreadTimeline {
  ThreadTimeline(this._reducer);

  final EventReducer _reducer;
  final _history = <String, ZoraEvent>{};
  final _runs = <String, RunTimelineState>{};
  final _next = <String, int>{};
  final _waiting = <String, Map<int, ZoraEvent>>{};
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

  /// Local echo and dispatch failures are UI state only.
  void addLocal(ZoraEvent event) {
    final runId = event.runId!;
    final state = _runs[runId] ?? const RunTimelineState();
    _runs[runId] = _reducer.reduceTimeline(state, event) ?? state;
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
    waiting[event.seq] = event;
    while (waiting.containsKey(next)) {
      final e = waiting.remove(next)!;
      var state = _runs[runId] ?? const RunTimelineState();
      if (e.type == 'message.started' &&
          e.payload['role'] == 'user' &&
          state.events.any((item) => item.seq == 0)) {
        // The server owns the user message ID. Drop this turn's local echo.
        final confirmed = state.events.where((item) => item.seq > 0);
        state = const RunTimelineState();
        for (final item in confirmed) {
          state = _reducer.reduceTimeline(state, item) ?? state;
        }
      }
      final reduced = _reducer.reduceTimeline(state, e);
      if (reduced == null) break;
      _runs[runId] = reduced;
      _next[runId] = ++next;
      _combined = null;
      yield e;
    }
  }

  /// A page is ascending within itself. Older pages are prepended by message
  /// ID, including when a single run crosses the boundary.
  void addPage(String threadId, Map payload) {
    final page = <String, ZoraEvent>{};
    for (final row in (payload['messages'] as List).whereType<Map>()) {
      if (row['thread_id'] != threadId) continue;
      final id = row['id'] as String;
      final content =
          jsonDecode(row['content_json'] as String) as Map<String, dynamic>;
      final role = row['role'] as String;
      final isTool = role == 'tool';
      page[id] = ZoraEvent(
        eventId: const Uuid().v4(),
        type: isTool ? 'tool.${content['tool_status']}' : 'message.completed',
        runId: row['run_id'] as String,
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
      );
    }
    // A reconnect refresh overlaps the newest cached page. Retain earlier
    // pages and their cursor whenever the two ranges are contiguous.
    final overlaps = !loadingOlder && page.keys.any(_history.containsKey);
    if (overlaps) {
      _history.addAll(page);
    } else {
      if (loadingOlder) page.addAll(_history);
      _history
        ..clear()
        ..addAll(page);
      beforeId = payload['has_more'] == true
          ? payload['next_before_id'] as String?
          : null;
    }
    loading = false;
    loadingOlder = false;
    _combined = null;
  }

  /// One ordered projection for the conversation's UI. Run IDs group turns,
  /// even when their timestamps or sequence numbers coincide.
  RunTimelineState get state => _combined ??= _combine();

  RunTimelineState _combine() {
    if (_history.isEmpty && _runs.length == 1) return _runs.values.single;
    final grouped = <String, List<ZoraEvent>>{};
    for (final row in _history.values) {
      grouped.putIfAbsent(row.runId!, () => []).add(row);
    }
    final events = <ZoraEvent>[];
    final messages = <String, String>{};
    final reasoning = <String, String>{};
    final toolArgs = <String, String>{};
    final pending = <String, ZoraEvent>{};
    final seen = <String>{};
    RunTimelineState? last;
    for (final runId in {...grouped.keys, ..._runs.keys}) {
      last = _runs[runId];
      if (last == null) {
        for (final row in grouped[runId]!) {
          events.add(row);
          if (row.type == 'message.completed') {
            messages[row.payload['message_id'] as String] =
                row.payload['delta'] as String;
          }
        }
        continue;
      }
      events.addAll(last.events);
      messages.addAll(last.messages);
      reasoning.addAll(last.reasoning);
      toolArgs.addAll(last.toolArgs);
      pending.addAll(last.pendingApprovals);
      seen.addAll(last.seenEventIds);
    }
    return RunTimelineState(
      events: events,
      messages: messages,
      reasoning: reasoning,
      toolArgs: toolArgs,
      pendingApprovals: pending,
      seenEventIds: seen,
      runStatus: last?.runStatus,
      isTerminal: last?.isTerminal ?? events.isNotEmpty,
    );
  }
}
