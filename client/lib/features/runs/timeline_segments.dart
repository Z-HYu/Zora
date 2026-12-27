part of 'thread_timeline.dart';

/// Immutable conversation view with turn boundaries for incremental renderers.
/// Underlying published event prefixes are shared, even across page prepends.
final class ThreadEvents extends UnmodifiableListView<ZoraEvent> {
  ThreadEvents._(this.turns) : super(_EventParts(turns));

  /// One fixed snapshot per visible turn, in server order.
  final List<List<ZoraEvent>> turns;

  @override
  Iterator<ZoraEvent> get iterator => turns.expand((turn) => turn).iterator;
}

/// Whether [current] preserves the entire [earlier] turn at identical offsets.
///
/// A change of source, an earlier history page, a moving tool boundary or the
/// handoff at `last_seq` invalidates the previous projection.
bool extendsTurn(List<ZoraEvent> current, List<ZoraEvent> earlier) {
  if (identical(current, earlier)) return true;
  if (current is RunEventPrefix) return current.extendsPrefix(earlier);
  return current is _MixedEvents &&
      earlier is _MixedEvents &&
      current.trailing.isEmpty &&
      earlier.trailing.isEmpty &&
      current.hasSameRows(earlier);
}

/// Returns the new events to index, or null when the projection must restart.
///
/// A saved AG-UI snapshot can end with tool arguments, reasoning completions
/// and activity surfaces. Keep them last in the public journal. Only text
/// deltas independent of that suffix can reuse its existing presentation.
({int start, int end})? turnUpdateRange(
  List<ZoraEvent> current,
  List<ZoraEvent> earlier,
) {
  if (extendsTurn(current, earlier)) {
    return (start: earlier.length, end: current.length);
  }
  if (current is! _MixedEvents ||
      earlier is! _MixedEvents ||
      !current.hasSameRows(earlier) ||
      !_sameParts(current.trailing, earlier.trailing)) {
    return null;
  }
  final start = earlier.length - earlier.trailing.length;
  final end = current.length - current.trailing.length;
  for (var i = earlier.stream.length; i < current.stream.length; i++) {
    final event = current.stream[i];
    if (event.type == 'message.delta') continue;
    // A first reasoning ID changes ordering and timing. Only extend an
    // already open block. A structural change follows the full render path.
    if (event.type != 'reasoning.message.delta' || i == 0) return null;
    final previous = current.stream[i - 1];
    if ((previous.type != 'reasoning.message.started' &&
            previous.type != 'reasoning.message.delta') ||
        previous.payload is! Map ||
        event.payload is! Map ||
        event.payload['message_id'] == null ||
        event.payload['message_id'] != previous.payload['message_id']) {
      return null;
    }
  }
  return (start: start, end: end);
}

/// Each insertion records the prior journal boundary and the immutable row.
/// Comparing these few rows proves continuity without reading old tokens.
final class _MixedEvents extends UnmodifiableListView<ZoraEvent> {
  _MixedEvents(
    this.stream,
    this.insertions,
    this.trailing,
    List<List<ZoraEvent>> parts,
  ) : super(_EventParts(parts));
  final RunEventPrefix stream;
  final List<(int, ZoraEvent)> insertions;
  final List<ZoraEvent> trailing;

  bool hasSameRows(_MixedEvents earlier) {
    if (!stream.extendsPrefix(earlier.stream) ||
        insertions.length != earlier.insertions.length) {
      return false;
    }
    for (var i = 0; i < insertions.length; i++) {
      if (insertions[i] != earlier.insertions[i]) return false;
    }
    return true;
  }
}

/// Concatenation by reference, with indexed reads for scroll and effect cursors.
final class _EventParts extends IterableBase<ZoraEvent> {
  _EventParts(this.parts) {
    for (final part in parts) {
      ends.add(length + part.length);
    }
  }
  final List<List<ZoraEvent>> parts;
  final ends = <int>[];

  @override
  int get length => ends.isEmpty ? 0 : ends.last;

  @override
  ZoraEvent elementAt(int index) {
    RangeError.checkValidIndex(index, this);
    var low = 0;
    var high = ends.length - 1;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (index < ends[mid]) {
        high = mid;
      } else {
        low = mid + 1;
      }
    }
    return parts[low][index - (low == 0 ? 0 : ends[low - 1])];
  }

  @override
  Iterator<ZoraEvent> get iterator => parts.expand((part) => part).iterator;
}

final class _ThreadText {
  List<Map<String, String>> _parts = const [];
  Map<String, String> _value = const {};

  Map<String, String> combine(Iterable<Map<String, String>> parts) {
    final next = parts.where((map) => map.isNotEmpty).toList();
    if (_sameParts(_parts, next)) return _value;
    _parts = next;
    if (next.length == 1) return _value = next.single;
    return _value = UnmodifiableMapView({for (final part in next) ...part});
  }
}

bool _sameParts(List<Object> left, List<Object> right) {
  if (left.length != right.length) return false;
  for (var i = 0; i < left.length; i++) {
    if (!identical(left[i], right[i])) return false;
  }
  return true;
}

/// Deduplicate across runs only on an explicit diagnostic enumeration.
final class _ThreadIds extends SetBase<String> {
  _ThreadIds(this.parts);
  final List<Set<String>> parts;
  late final _all = {for (final ids in parts) ...ids};

  @override
  int get length => _all.length;
  @override
  Iterator<String> get iterator => _all.iterator;
  @override
  bool contains(Object? value) => parts.any((part) => part.contains(value));
  @override
  String? lookup(Object? value) => contains(value) ? value as String : null;
  @override
  Set<String> toSet() => _all.toSet();
  @override
  bool add(String value) => throw UnsupportedError('Read-only thread');
  @override
  bool remove(Object? value) => throw UnsupportedError('Read-only thread');
}

/// Saved rows own their text up to last_seq. A completed run covered by a
/// reconnect replacement must never contribute older unloaded messages.
final class _TurnWindow {
  _TurnWindow(this.id);
  final String id;
  int ordinal = 0;
  List<ZoraEvent> saved = const [];
  final _parts = <ZoraEvent, _SavedParts>{};
  RunTimelineState? _stream;
  RunTimelineState? _view;
  bool? _closed;

  void update(int order, List<ZoraEvent> rows) {
    ordinal = order;
    if (!_sameParts(saved, rows)) {
      saved = rows;
      _parts.clear();
      _view = null;
    }
  }

  RunTimelineState project(_RunStream? run, int savedThrough) {
    final stream = run?.state;
    final closed = stream == null || ordinal <= savedThrough;
    if (_view != null && identical(_stream, stream) && _closed == closed) {
      return _view!;
    }
    _stream = stream;
    _closed = closed;
    return _view = _build(run, stream, savedThrough);
  }

  RunTimelineState _build(
    _RunStream? run,
    RunTimelineState? stream,
    int savedThrough,
  ) {
    final closed = stream == null || ordinal <= savedThrough;
    final rows = saved.where((row) {
      final through = row.payload['last_seq'] as int;
      return closed ||
          through == 0 ||
          stream.events.length < through ||
          row.payload['role'] == 'user';
    }).toList();
    if (!closed && rows.isEmpty) return stream;
    final messages = <String, String>{};
    final reasoning = <String, String>{};
    final toolArgs = <String, String>{};
    final events = <ZoraEvent>[];
    for (final row in rows) {
      if (row.type == 'message.completed') {
        messages[row.payload['message_id'] as String] =
            row.payload['delta'] as String;
      }
    }
    if (!closed) {
      stream.messages.forEach(
        (id, text) => messages.putIfAbsent(id, () => text),
      );
      reasoning.addAll(stream.reasoning);
      toolArgs.addAll(stream.toolArgs);
    }
    for (final row in rows) {
      if (closed) events.add(row);
      if (!closed && stream.events.length >= (row.payload['last_seq'] as int)) {
        continue;
      }
      final parts = _parts.putIfAbsent(row, () => _SavedParts(row));
      events.addAll(parts.events);
      reasoning.addAll(parts.reasoning);
      toolArgs.addAll(parts.toolArgs);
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

    return RunTimelineState(
      events: closed
          ? UnmodifiableListView(events)
          : _mergeMessages(rows, run!, stream.events, events),
      messages: UnmodifiableMapView(messages),
      reasoning: UnmodifiableMapView(reasoning),
      toolArgs: UnmodifiableMapView(toolArgs),
      seenEventIds: closed ? const {} : stream.seenEventIds,
    );
  }

  // Replay boundaries, including tool progress, are indexed on admission.
  // Usually every retained user message is already in the live prefix.
  List<ZoraEvent> _mergeMessages(
    List<ZoraEvent> rows,
    _RunStream run,
    List<ZoraEvent> stream,
    List<ZoraEvent> extras,
  ) {
    final matches = [
      for (var i = 0; i < rows.length; i++)
        if (run.completions[rows[i].payload['message_id']] case final match?)
          (row: i, offset: match.offset, before: match.before),
    ]..sort((a, b) => a.offset.compareTo(b.offset));
    final parts = <List<ZoraEvent>>[];
    final insertions = <(int, ZoraEvent)>[];
    var nextRow = 0;
    var nextEvent = 0;
    void insert(int endRow, int boundary) {
      if (endRow <= nextRow) return;
      if (nextEvent < boundary) {
        parts.add(UnmodifiableListView(stream.getRange(nextEvent, boundary)));
      }
      final saved = UnmodifiableListView(rows.getRange(nextRow, endRow));
      parts.add(saved);
      for (final row in saved) {
        insertions.add((boundary, row));
      }
      nextEvent = boundary;
    }

    for (final match in matches) {
      if (match.row < nextRow) continue;
      insert(match.row, match.before);
      nextRow = match.row + 1;
    }
    insert(rows.length, run.committed);
    if (parts.isEmpty && extras.isEmpty) return stream;
    if (nextEvent < stream.length) {
      parts.add(
        UnmodifiableListView(stream.getRange(nextEvent, stream.length)),
      );
    }
    if (extras.isNotEmpty) parts.add(extras);
    return _MixedEvents(stream as RunEventPrefix, insertions, extras, parts);
  }
}

/// Derived only from an immutable saved row. Reuse both event identity and
/// detached nested activity payloads while its live journal catches up.
final class _SavedParts {
  final events = <ZoraEvent>[];
  final reasoning = <String, String>{};
  final toolArgs = <String, String>{};

  _SavedParts(ZoraEvent row) {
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
          _savedEvent(row, 'reasoning.message.completed', {'message_id': id}),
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
}
