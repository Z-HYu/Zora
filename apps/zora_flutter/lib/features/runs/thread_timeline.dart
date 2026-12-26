import 'dart:collection';

import 'package:uuid/uuid.dart';

import '../../agent_client/event_reducer.dart';
import '../../agent_client/models.dart';
import '../../agent_client/run_operation.dart';
import 'immutable_json.dart';

/// State of the current history page. A failed request keeps its cursor.
enum HistoryPageState { initial, loading, loaded, failed }

/// Construct a display-only event without advancing the journal cursor.
ZoraEvent _savedEvent(
  ZoraEvent owner,
  String type,
  Map payload, {
  int? timestamp,
}) => ZoraEvent(
  eventId: '${owner.eventId}/$type/${payload['message_id'] ?? ''}',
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

  /// Yields only newly contiguous events, including buffered live events that
  /// a replay page unblocks. Side effects are dispatched by the owner.
  Iterable<ZoraEvent> accept(ZoraEvent event) sync* {
    final runId = event.runId;
    if (runId == null || event.seq < 1) return;
    final stream = _runs.putIfAbsent(runId, _RunStream.new);
    for (final accepted in stream.accept(event, _reducer, maxBufferedEvents)) {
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
    final grouped = <String, List<ZoraEvent>>{};
    final runOrder = <String, int>{};
    for (final row in _history) {
      grouped.putIfAbsent(row.runId!, () => []).add(row);
      runOrder[row.runId!] = row.runSeq!;
    }
    for (final entry in _runs.entries) {
      final state = entry.value.state;
      if (state == null) continue;
      final seq = state.events.first.runSeq!;
      if (seq > _savedThrough) runOrder[entry.key] = seq;
    }
    final runIds = runOrder.keys.toList()
      ..sort((a, b) => runOrder[a]!.compareTo(runOrder[b]!));

    final events = <ZoraEvent>[];
    final messages = <String, String>{};
    final reasoning = <String, String>{};
    final toolArgs = <String, String>{};
    final seen = <String>{};
    for (final runId in runIds) {
      final stream = _runs[runId]?.state;
      final closed = stream == null || runOrder[runId]! <= _savedThrough;
      final rows = (grouped[runId] ?? const <ZoraEvent>[]).where((row) {
        final through = row.payload['last_seq'] as int;
        return closed ||
            through == 0 ||
            stream.events.length < through ||
            row.payload['role'] == 'user';
      }).toList();
      for (final row in rows) {
        if (row.type == 'message.completed') {
          messages[row.payload['message_id'] as String] =
              row.payload['delta'] as String;
        }
      }
      if (!closed) {
        events.addAll(_mergeMessages(rows, stream.events));
        stream.messages.forEach(
          (id, text) => messages.putIfAbsent(id, () => text),
        );
        reasoning.addAll(stream.reasoning);
        toolArgs.addAll(stream.toolArgs);
        seen.addAll(stream.seenEventIds);
      }
      for (final row in rows) {
        if (closed) events.add(row);
        if (!closed &&
            stream.events.length >= (row.payload['last_seq'] as int)) {
          continue;
        }
        if (row.payload['tool_calls'] case final List calls) {
          for (final call in calls) {
            final id = call['id'] as String;
            toolArgs[id] = call['function']['arguments'] as String;
            events.add(
              _savedEvent(row, 'tool.args_delta', {
                'tool_call_id': id,
                'tool_name': call['function']['name'],
              }),
            );
          }
        }
        for (final part in row.payload['parts'] as List) {
          final id = part['id'] as String;
          if (part['role'] == 'reasoning') {
            reasoning[id] = part['content'] as String;
            events.add(
              _savedEvent(row, 'reasoning.message.completed', {
                'message_id': id,
              }),
            );
          } else if (part['role'] == 'activity') {
            events.add(
              _savedEvent(row, 'activity.snapshot', {
                'message_id': id,
                'activity_type': part['activityType'],
                'content': part['content'],
              }),
            );
          }
        }
      }
      if (closed) {
        final terminal = rows.lastOrNull?.payload['terminal'];
        if (terminal is Map) {
          events.add(
            _savedEvent(
              rows.last,
              'run.${terminal['status']}',
              terminal,
              timestamp: terminal['created_at'] as int?,
            ),
          );
        } else {
          final last = stream?.events.lastOrNull;
          if (last != null &&
              (last.type == 'run.failed' || last.type == 'run.cancelled')) {
            events.add(last);
          }
        }
      }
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
      pendingTurn: pendingTurn,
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
