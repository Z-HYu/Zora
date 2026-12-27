part of 'timeline_builder.dart';

/// Presentation cache for a single thread. No subscriptions or effects.
///
/// The owner supplies immutable snapshots and calls [clear] on scope changes.
/// Each turn retains its indexes while its journal prefix is preserved. A
/// replaced history window invalidates only the affected segments.
final class TimelineProjector {
  RunTimelineState? _previous;
  String? _locale;
  List<TimelineItem> _items = const [];
  Map<String?, _TurnProjection> _turns = {};
  int _processed = 0;

  /// Events actually indexed since [clear], including history replacements.
  /// This is a diagnostic count, never a replay cursor.
  int get processedEvents => _processed;

  /// Drops all retained turn data and cached presentation identities.
  void clear() {
    _previous = null;
    _turns.clear();
    _items = const [];
    _processed = 0;
  }

  /// Repeated calls with the same [state] return the same read-only list.
  List<TimelineItem> project(
    RunTimelineState state, {
    AppLocalizations? strings,
  }) {
    final l10n = strings ?? defaultStrings;
    // A retained event prefix may already contain localized step descriptions.
    if (_locale != l10n.localeName) {
      clear();
      _locale = l10n.localeName;
    }
    if (identical(_previous, state)) return _items;
    final segments = switch (state.events) {
      ThreadEvents(:final turns) => turns,
      RunEventPrefix prefix => [prefix],
      final events => _splitTurns(events),
    };
    final next = <String?, _TurnProjection>{};
    final items = <TimelineItem>[];
    var echo = _echo(state, l10n);
    for (final segment in segments) {
      if (segment.isEmpty) continue;
      final id = segment.first.runId;
      final active = id != null && id == state.activeRunId;
      var turn = _turns[id];
      final range = turn == null
          ? null
          : turnUpdateRange(segment, turn.turnEvents);
      if (turn == null || range == null) turn = _TurnProjection(l10n);
      next[id] = turn;
      if (!identical(turn.turnEvents, segment) ||
          active ||
          active != turn.active) {
        final end = range?.end ?? segment.length;
        for (var i = range?.start ?? 0; i < end; i++) {
          turn.append(segment[i], state);
          _processed++;
        }
        turn.turnEvents = segment;
        turn.active = active;
        turn.items = turn.render(state);
      }
      final projected = turn.items;
      if (echo != null && id == echo.runId) {
        // Preserve attachment-only input until the matching user text arrives.
        final user = projected.whereType<TimelineUserMessage>().firstOrNull;
        if (user == null) items.add(echo);
        for (final item in projected) {
          items.add(
            user != null && identical(item, user) && user.text.isEmpty
                ? echo
                : item,
          );
        }
        echo = null;
      } else {
        items.addAll(projected);
      }
    }
    if (echo != null) items.add(echo);
    _turns = next;
    _previous = state;
    return _items = List.unmodifiable(items);
  }

  TimelineUserMessage? _echo(RunTimelineState state, AppLocalizations l10n) {
    final pending = state.pendingTurn;
    final turn = pending?.turn;
    TimelineUserMessage? echo;
    if (pending != null && turn != null) {
      echo = TimelineUserMessage(
        messageId: pending.commandId,
        runId: pending.runId,
        text: turn.text,
        createdAt: turn.createdAt,
        privacyMode: turn.privacyMode,
        skillSelection: turn.skillSelection,
        directImage: turn.echo['direct_image'] == true,
        attachments: _parseMessageAttachments(turn.echo['attachments'], l10n),
        delivery: pending,
      );
    }
    return echo;
  }
}
