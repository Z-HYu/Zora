import 'dart:collection';

import 'package:uuid/uuid.dart';

import '../../agent_client/event_reducer.dart';
import '../../agent_client/models.dart';
import '../../agent_client/run_operation.dart';
import 'immutable_json.dart';

part 'timeline_segments.dart';

/// State of the current history page. A failed request keeps its cursor.
enum HistoryPageState { initial, loading, loaded, failed }

/// Construct a display-only event without advancing the journal cursor.
ZoraEvent _savedEvent(
  ZoraEvent owner,
  String type,
  Map payload, {
  int? timestamp,
}) => ZoraEvent(
  eventId:
      '${owner.eventId}/$type/${payload['message_id'] ?? payload['tool_call_id'] ?? ''}',
  type: type,
  runId: owner.runId,
  runSeq: owner.runSeq,
  threadId: owner.threadId,
  seq: 0,
  createdAt: timestamp ?? owner.createdAt,
  source: owner.source,
  scope: owner.scope,
  isReplay: true,
  payload: freezeRow(Map<String, dynamic>.from(payload)),
);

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
  // Completed streams remain available for sequence verification, but their
  // messages must only appear on pages the user has actually loaded.
  int _savedThrough = 0;
  RunTimelineState? _combined;
  List<_TurnWindow>? _order;
  final _turns = <String, _TurnWindow>{};
  final _messages = _ThreadText();
  final _reasoning = _ThreadText();
  final _arguments = _ThreadText();
  int _historyBytes = 0;

  /// Retained journal entries, buffered events and loaded history rows.
  int get eventCount => _runs.values.fold(
    _history.length,
    (count, run) => count + run.cursor + run.waiting.length,
  );

  /// Soft cache weight in bytes, including nested JSON, independent of paging.
  /// This is a per-envelope estimate, not a Dart heap measurement.
  int get estimatedBytes =>
      _runs.values.fold(_historyBytes, (bytes, run) => bytes + run.bytes);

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
    for (final event in stream.waiting.values) {
      stream.bytes -= _eventBytes(event);
    }
    stream.waiting.clear();
    stream.waitingIds.clear();
  }

  /// Yields only newly contiguous events, including buffered live events that
  /// a replay page unblocks. Side effects are dispatched by the owner.
  Iterable<ZoraEvent> accept(ZoraEvent event) sync* {
    final runId = event.runId;
    if (runId == null || event.seq < 1) return;
    final stream = _runs.putIfAbsent(
      runId,
      () => _RunStream(_reducer.newRun()),
    );
    for (final accepted in stream.accept(event, maxBufferedEvents)) {
      if (stream.cursor == 1) _order = null;
      _combined = null;
      yield accepted;
    }
  }

  /// Reconnect replaces the saved window through the last closed run known
  /// when the request was issued. Input recovery preserves older pages.
  void addPage(
    String threadId,
    Map payload, {
    bool refresh = false,
    int? replaceThrough,
  }) {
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
      final parts = row['content_json'] as List;
      if (parts.isEmpty) continue;
      final primary = parts.first as Map;
      final role = row['role'] as String;
      if (primary['id'] != id || primary['role'] != role) {
        throw const FormatException('Saved message identity mismatch');
      }
      for (final part in parts.skip(1)) {
        if (part is! Map ||
            part['id'] is! String ||
            !(part['role'] == 'reasoning' && part['content'] is String ||
                part['role'] == 'activity' &&
                    part['content'] is Map &&
                    part['activityType'] is String)) {
          throw const FormatException('Invalid saved message part');
        }
      }
      for (final call in (primary['toolCalls'] as List? ?? const [])) {
        if (call is! Map ||
            call['id'] is! String ||
            call['function'] is! Map ||
            call['function']['name'] is! String ||
            call['function']['arguments'] is! String) {
          throw const FormatException('Invalid saved tool call');
        }
      }
      final content = {
        ...?primary['metadata'] as Map?,
        'tool_call_id': ?primary['toolCallId'],
        'parts': parts.skip(1).toList(),
        'tool_calls': ?primary['toolCalls'],
        'last_seq': row['last_seq'] ?? 0,
        'terminal': ?row['terminal'],
      };
      final isTool = role == 'tool';
      final text = primary['content'];
      if (id.isEmpty ||
          runId.isEmpty ||
          (row['run_seq'] as int) < 1 ||
          text is! String) {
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
            if (isTool) 'result': content['result'] ?? text else 'delta': text,
          }),
        ),
      );
    }
    final before = payload['has_more'] == true
        ? payload['next_before_id'] as String
        : null;
    if (replaceThrough != null) {
      _history
        ..clear()
        ..addAll(page);
      _savedThrough = replaceThrough;
      beforeId = before;
    } else {
      final oldLength = _history.length;
      _history.removeWhere((row) => ids.contains(row.payload['message_id']));
      final overlap = _history.length < oldLength;
      _history.insertAll(refresh ? _history.length : 0, page);
      if (!refresh || !overlap || before == null) beforeId = before;
    }
    _historyBytes = _history.fold(0, (bytes, row) => bytes + _eventBytes(row));
    _order = null;
    pageState = HistoryPageState.loaded;
    _combined = null;
  }

  /// Saved input also confirms a turn whose live message was interrupted.
  bool hasSavedInput(String runId) => _history.any(
    (row) => row.runId == runId && row.payload['role'] == 'user',
  );

  /// A thread-list refresh can change the active run without adding events.
  RunTimelineState stateFor({
    required String? activeRunId,
    required String? latestRunId,
    required String? status,
    RunOperation? pendingTurn,
  }) {
    final displayRunId = activeRunId ?? latestRunId;
    final active = _runs[activeRunId]?.state;
    if (active != null &&
        _runs.length == 1 &&
        _history.isEmpty &&
        pendingTurn == null &&
        active.runStatus != null &&
        (status == null || status == active.runStatus)) {
      return active;
    }
    final runStatus = status ?? active?.runStatus;
    final cached = _combined;
    if (cached != null &&
        cached.activeRunId == activeRunId &&
        cached.displayRunId == displayRunId &&
        cached.pendingTurn == pendingTurn &&
        cached.runStatus == runStatus) {
      return cached;
    }
    return _combined = _combine(
      activeRunId,
      displayRunId,
      runStatus,
      pendingTurn,
    );
  }

  RunTimelineState _combine(
    String? activeRunId,
    String? displayRunId,
    String? status,
    RunOperation? pendingTurn,
  ) {
    final windows = _order ??= _orderedWindows();
    final states = [
      for (final window in windows)
        window.project(_runs[window.id], _savedThrough),
    ];
    return RunTimelineState(
      activeRunId: activeRunId,
      displayRunId: displayRunId,
      events: ThreadEvents._(List.unmodifiable(states.map((s) => s.events))),
      messages: _messages.combine(states.map((s) => s.messages)),
      reasoning: _reasoning.combine(states.map((s) => s.reasoning)),
      toolArgs: _arguments.combine(states.map((s) => s.toolArgs)),
      pendingApprovals:
          _runs[displayRunId]?.state?.pendingApprovals ?? const {},
      seenEventIds: UnmodifiableSetView(
        _ThreadIds(states.map((s) => s.seenEventIds).toList()),
      ),
      runStatus: status,
      pendingTurn: pendingTurn,
    );
  }

  // Only a first contiguous event or a changed history page can alter order.
  List<_TurnWindow> _orderedWindows() {
    final grouped = <String, List<ZoraEvent>>{};
    final runOrder = <String, int>{};
    for (final row in _history) {
      grouped.putIfAbsent(row.runId!, () => []).add(row);
      runOrder[row.runId!] = row.runSeq!;
    }
    for (final entry in _runs.entries) {
      if (entry.value.cursor == 0) continue;
      final seq = entry.value.log[0].runSeq!;
      if (seq > _savedThrough) runOrder[entry.key] = seq;
    }
    final runIds = runOrder.keys.toList()
      ..sort((a, b) => runOrder[a]!.compareTo(runOrder[b]!));

    _turns.removeWhere((id, _) => !runOrder.containsKey(id));
    return [
      for (final id in runIds)
        (_turns[id] ??= _TurnWindow(id))
          ..update(runOrder[id]!, grouped[id] ?? const []),
    ];
  }
}

/// The run's event list contains exactly one event for each committed sequence
/// starting at one. History rows and local echoes never enter this list.
class _RunStream {
  _RunStream(this.log);

  final RunAccumulator log;
  RunTimelineState? get state => log.snapshot;
  int bytes = 0;
  // Boundaries around completed messages are enough to splice a saved page
  // into a partial replay. Never walk the intervening tokens on every frame.
  final completions = <String, ({int offset, int before})>{};
  int committed = 0;
  final waiting = <int, ZoraEvent>{};
  final waitingIds = <String>{};
  String? error;

  int get cursor => log.length;

  Iterable<ZoraEvent> accept(ZoraEvent event, int limit) sync* {
    if (error != null) return;
    final known = event.seq <= cursor ? log[event.seq - 1] : waiting[event.seq];
    if (known != null) {
      if (known.eventId != event.eventId) error = 'SEQUENCE_CONFLICT';
      return;
    }
    if (log.contains(event.eventId) || waitingIds.contains(event.eventId)) {
      error = 'EVENT_ID_CONFLICT';
      return;
    }
    if (event.seq > cursor + 1) {
      if (waiting.length >= limit) {
        error = 'BUFFER_OVERFLOW';
        return;
      }
      waiting[event.seq] = _snapshot(event);
      bytes += _eventBytes(event);
      waitingIds.add(event.eventId);
      return;
    }

    ZoraEvent? next = _snapshot(event);
    bytes += _eventBytes(next);
    while (next != null) {
      // Both committed and buffered event IDs were checked before insertion.
      log.append(next);
      if (next.type == 'message.completed' ||
          next.type == 'tool.completed' ||
          next.type == 'tool.failed' ||
          next.type == 'tool.denied') {
        if (next.payload case {'message_id': final String id}) {
          completions.putIfAbsent(
            id,
            () => (offset: cursor, before: committed),
          );
        }
        committed = cursor;
      } else if (next.type == 'run.started' || next.type.startsWith('tool.')) {
        committed = cursor;
      }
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

// Two bytes per UTF-16 code unit plus a fixed allowance for envelope/index
// references. Keep the estimate local and never serialize sensitive payloads.
int _eventBytes(ZoraEvent event) =>
    160 +
    2 * (event.eventId.length + event.type.length) +
    _jsonBytes(event.payload);

int _jsonBytes(Object? value) {
  if (value is String) return 16 + 2 * value.length;
  if (value is List) {
    return value.fold<int>(24, (sum, item) => sum + 8 + _jsonBytes(item));
  }
  if (value is Map) {
    var total = 48;
    value.forEach((key, item) {
      total += 16 + _jsonBytes(key) + _jsonBytes(item);
    });
    return total;
  }
  return 8;
}
