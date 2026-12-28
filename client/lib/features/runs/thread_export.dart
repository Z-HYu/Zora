import 'dart:async';

import 'package:i18n/i18n.dart';
import 'package:uuid/uuid.dart';

import '../../agent_client/event_reducer.dart';
import '../../app/runtime_events.dart';
import 'run_repository.dart';
import 'thread_timeline.dart';
import 'widgets/timeline_builder.dart';

/// Reads saved user and assistant text without selecting or paging the open chat.
///
/// [repository] and [source] must belong to the same Runtime. Returns an empty
/// string for no visible text. A failed read, a 30-second page timeout or a
/// connection or scope change aborts the export without returning partial text.
Future<String> exportThreadMarkdown({
  required RunRepository repository,
  required RuntimeEvents source,
  required String threadId,
  required String title,
  required AppLocalizations strings,
}) async {
  final scope = repository.runScope;
  final pages = <String>[];
  final cursors = <String>{};
  String? before;
  String? command;
  Completer<Map>? pending;
  var interrupted = false;

  void abort([Object? error]) {
    interrupted = true;
    final read = pending;
    if (read != null && !read.isCompleted) {
      read.completeError(error ?? StateError('Thread export interrupted'));
    }
  }

  void checkConnection() {
    if (interrupted ||
        !repository.isConnected ||
        repository.runScope != scope) {
      throw StateError('Thread export interrupted');
    }
  }

  final connections = source.connectionStatus.listen(
    (connected) {
      if (!connected || repository.runScope != scope) abort();
    },
    onError: abort,
    onDone: abort,
  );
  final events = source.events.listen(
    (event) {
      final payload = event.payload;
      if (event.seq != 0 || event.isReplay || payload is! Map) return;
      if (event.type == 'thread.deleted' && payload['thread_id'] == threadId) {
        return abort();
      }
      final read = pending;
      if (read == null ||
          read.isCompleted ||
          payload['command_id'] != command) {
        return;
      }
      if (event.type == 'error' || event.type == 'device.command_rejected') {
        return abort();
      }
      if (event.type == 'thread.messages_response' &&
          payload['thread_id'] == threadId) {
        read.complete(payload);
      }
    },
    onError: abort,
    onDone: abort,
  );
  try {
    checkConnection();
    do {
      command = const Uuid().v4();
      pending = Completer<Map>();
      repository.fetchThreadMessages(
        threadId,
        beforeId: before,
        commandId: command,
      );
      final page = await pending.future.timeout(const Duration(seconds: 30));
      checkConnection();
      if (page['has_more'] is! bool) {
        throw const FormatException('Invalid history page');
      }
      // Each page is chronological. Keep only its rendered text between reads.
      final timeline = ThreadTimeline(const EventReducer())
        ..addPage(threadId, page);
      before = timeline.beforeId;
      if (before != null && (before.isEmpty || !cursors.add(before))) {
        throw const FormatException('Invalid history cursor');
      }
      final state = timeline.stateFor(
        activeRunId: null,
        latestRunId: null,
        status: null,
      );
      final body = StringBuffer();
      for (final item in buildTimelineItems(state, strings: strings)) {
        final (role, text) = switch (item) {
          TimelineUserMessage(:final text) => (strings.runExportUser, text),
          TimelineAssistantMessage(:final text) => (strings.appAssistant, text),
          _ => ('', ''),
        };
        if (text.trim().isNotEmpty) body.write('\n\n## $role\n\n$text');
      }
      if (body.isNotEmpty) pages.add(body.toString());
    } while (before != null);
  } finally {
    unawaited(events.cancel());
    unawaited(connections.cancel());
  }
  return pages.isEmpty ? '' : '# $title${pages.reversed.join()}\n';
}
