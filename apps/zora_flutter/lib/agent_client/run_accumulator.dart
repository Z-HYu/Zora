part of 'event_reducer.dart';

/// The fixed prefix of a single writer's append-only journal.
///
/// A later snapshot can prove it extends an older one without inspecting every
/// event. A replay replacement or another connection uses a different writer.
final class RunEventPrefix extends UnmodifiableListView<ZoraEvent> {
  RunEventPrefix._(this._journal) : super(_journal.take(_journal.length));

  final List<ZoraEvent> _journal;

  /// Whether every event in [earlier] occurs unchanged at the same index here.
  bool extendsPrefix(List<ZoraEvent> earlier) =>
      earlier is RunEventPrefix &&
      identical(_journal, earlier._journal) &&
      length >= earlier.length;
}

/// Indexed live/replay accumulator. Own one per run until eviction or deletion.
///
/// Append only ordered, detached envelopes. The owner handles gaps, conflicts
/// and retries. Reading [snapshot] commits pending text and never moves cursors.
final class RunAccumulator {
  RunAccumulator._();

  final _values = _RunValues(const RunTimelineState());
  final _journal = <ZoraEvent>[];
  final _offsets = <String, int>{};
  RunTimelineState? _published;

  /// Number of accepted events, including any unpublished deltas.
  int get length => _journal.length;

  /// Reads a zero-based index without materializing the presentation state.
  ZoraEvent operator [](int index) => _journal[index];

  /// Looks up an event identity even before the next snapshot is published.
  bool contains(String eventId) => _offsets.containsKey(eventId);

  /// Applies [event] once. Returns false for an already committed event ID.
  bool append(ZoraEvent event) {
    if (contains(event.eventId)) return false;
    _values.apply(event);
    _offsets[event.eventId] = length;
    _journal.add(event);
    _published = null;
    return true;
  }

  /// Immutable per-batch state or null before the first event.
  RunTimelineState? get snapshot {
    if (_journal.isEmpty) return null;
    if (_published != null) return _published;
    final prefix = RunEventPrefix._(_journal);
    return _published = _values.snapshot(
      _journal.last.runId,
      prefix,
      UnmodifiableSetView(_PrefixIds(prefix, _offsets)),
    );
  }
}

/// A shared index is safe because offsets never change and each view enforces
/// its own high watermark, including for lookup and iteration.
final class _PrefixIds extends SetBase<String> {
  _PrefixIds(this.events, this.offsets);
  final RunEventPrefix events;
  final Map<String, int> offsets;

  @override
  int get length => events.length;
  @override
  bool contains(Object? value) => (offsets[value] ?? length) < length;
  @override
  String? lookup(Object? value) => contains(value) ? value as String : null;
  @override
  Iterator<String> get iterator => events.map((e) => e.eventId).iterator;
  @override
  Set<String> toSet() => {...this};
  @override
  bool add(String value) => throw UnsupportedError('Read-only prefix');
  @override
  bool remove(Object? value) => throw UnsupportedError('Read-only prefix');
}

/// Pending fragments exist only for IDs touched since the last publication.
final class _TextDeltas {
  _TextDeltas(this._published);
  Map<String, String> _published;
  final _pending = <String, StringBuffer>{};

  void append(Object? key, Object? delta) {
    final id = key?.toString();
    if (id == null || id.isEmpty) return;
    final text = delta?.toString() ?? '';
    if (text.isEmpty && _published.containsKey(id)) return;
    _pending.putIfAbsent(id, StringBuffer.new).write(text);
  }

  Map<String, String> commit() {
    if (_pending.isEmpty) return _published;
    final next = {..._published};
    _pending.forEach((id, buffer) {
      next[id] = (next[id] ?? '') + buffer.toString();
    });
    _pending.clear();
    return _published = UnmodifiableMapView(next);
  }
}

/// The single set of reduction rules for both pure and batched callers.
final class _RunValues {
  _RunValues(RunTimelineState state)
    : messages = _TextDeltas(state.messages),
      reasoning = _TextDeltas(state.reasoning),
      toolArgs = _TextDeltas(state.toolArgs),
      pending = state.pendingApprovals,
      status = state.runStatus;

  final _TextDeltas messages;
  final _TextDeltas reasoning;
  final _TextDeltas toolArgs;
  Map<String, ZoraEvent> pending;
  String? status;

  void apply(ZoraEvent event) {
    final payload = event.payload;
    if (payload is Map) {
      switch (event.type) {
        case 'message.started':
        case 'message.delta':
        case 'message.completed':
          messages.append(payload['message_id'], payload['delta']);
        case 'reasoning.message.delta':
        case 'reasoning.message.started':
        case 'reasoning.started':
          reasoning.append(payload['message_id'], payload['delta']);
        case 'tool.args_delta':
          toolArgs.append(payload['tool_call_id'], payload['delta']);
        case 'approval.requested':
          final id = payload['approval_id']?.toString();
          if (id != null && id.isNotEmpty) {
            pending = UnmodifiableMapView({...pending, id: event});
          }
        case 'approval.resolved':
        case 'approval.expired':
          final id = payload['approval_id']?.toString();
          if (pending.containsKey(id)) {
            pending = UnmodifiableMapView({...pending}..remove(id));
          }
        case 'run.status_changed':
          final next = payload['status']?.toString();
          if (next != null && next.isNotEmpty) status = next;
      }
    }
    status = switch (event.type) {
      'run.started' || 'run.resumed' => 'running',
      'run.paused' => 'paused',
      'run.completed' => 'completed',
      'run.failed' => 'failed',
      'run.cancelled' => 'cancelled',
      _ => status,
    };
  }

  RunTimelineState snapshot(
    String? id,
    List<ZoraEvent> events,
    Set<String> seen,
  ) => RunTimelineState(
    activeRunId: RunStatus.parse(status).isTerminal ? null : id,
    displayRunId: id,
    events: events,
    messages: messages.commit(),
    reasoning: reasoning.commit(),
    toolArgs: toolArgs.commit(),
    pendingApprovals: pending,
    runStatus: status,
    seenEventIds: seen,
  );
}
