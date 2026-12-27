import '../../agent_client/event_reducer.dart';
import 'tool_presentation.dart';
import 'widgets/run_image_view.dart';
import 'widgets/timeline_builder.dart';

/// A slot follows request order even when another call finishes first.
class RunMediaSlot {
  const RunMediaSlot.ready(RunImage this.image) : pending = null;
  const RunMediaSlot.loading(ProcessStep this.pending) : image = null;

  final RunImage? image;
  final ProcessStep? pending;
}

/// Session history uses the same attachment parsing and tool matching as chat.
class RunMedia {
  final List<RunMediaSlot> slots;
  final List<MessageAttachment> files;
  final List<RunImage> images;
  ProcessStep? get generating =>
      slots.map((slot) => slot.pending).whereType<ProcessStep>().lastOrNull;

  RunMedia._(this.slots, this.files)
    : images = slots.map((slot) => slot.image).whereType<RunImage>().toList();

  factory RunMedia.fromTimeline(RunTimelineState state) =>
      RunMedia.fromItems(buildTimelineItems(state));

  /// Derives attachments from the already projected presentation items.
  factory RunMedia.fromItems(List<TimelineItem> items) {
    final slots = <Object, RunMediaSlot>{};
    final files = <MessageAttachment>[];
    final paths = <String>{};
    for (final item in items) {
      if (item is TimelineUserMessage) {
        for (final file in item.attachments) {
          final path = item.isRemote ? null : localMediaPath(file.path);
          if (path != null && !paths.add(path)) continue;
          if (path != null && file.isImage) {
            slots[path] = RunMediaSlot.ready(
              RunImage(path: path, name: file.name, size: file.sizeLabel),
            );
          } else {
            files.add(
              MessageAttachment(
                name: file.name,
                path: path,
                sizeLabel: file.sizeLabel,
                isImage: file.isImage,
              ),
            );
          }
        }
      } else if (item is TimelineProcess) {
        for (final step in item.steps) {
          if (!step.isImageGeneration && !step.isCapture) continue;
          if (step.isImageGeneration && item.isRunning && step.isInFlight) {
            final count = step.imageLayout.count;
            for (var i = 0; i < count; i++) {
              slots[(step.id, i)] = RunMediaSlot.loading(step);
            }
          }
          for (final image in step.images) {
            final path = localMediaPath(image.path);
            if (path == null) continue;
            paths.add(path);
            slots[path] = RunMediaSlot.ready(
              RunImage(
                name: path.split(RegExp(r'[/\\]')).last,
                path: path,
                dimensions: image.width != null && image.height != null
                    ? '${image.width}×${image.height}'
                    : null,
                size: image.bytes == null ? null : mediaSize(image.bytes!),
              ),
            );
          }
        }
      }
    }
    return RunMedia._(slots.values.toList(), files);
  }

  /// Ignore streaming text and reasoning deltas. Rebuild after optimistic
  /// events are replaced or the current run is reloaded.
  static bool changed(RunTimelineState before, RunTimelineState after) {
    if (before.activeRunId != after.activeRunId) return true;
    final old = before.events;
    final events = after.events;
    if (identical(old, events)) return false;
    if (events.length < old.length ||
        (old.isNotEmpty &&
            old.last.eventId != events[old.length - 1].eventId)) {
      return true;
    }
    for (var i = old.length; i < events.length; i++) {
      final event = events[i];
      if (event.type == 'tool.args_delta') {
        // Refresh on identification or a complete argument object, not on
        // each token of a long prompt.
        if (event.payload is! Map) continue;
        final p = event.payload as Map;
        final id = p['tool_call_id']?.toString();
        if (ToolPresentation.forName(p['tool_name']) ==
                ToolPresentation.imageGeneration &&
            !before.toolArgs.containsKey(id)) {
          return true;
        }
        if (after.toolArgs[id]?.trimRight().endsWith('}') == true) return true;
        continue;
      }
      if (event.type.startsWith('run.') || event.type.startsWith('tool.')) {
        return true;
      }
      if (event.type.startsWith('message.') &&
          event.payload is Map &&
          (event.payload['role'] == 'user' ||
              event.payload['attachments'] != null ||
              event.type == 'message.completed')) {
        return true;
      }
    }
    return false;
  }
}

/// Never interpret a remote URL or embedded data as a local filesystem path.
String? localMediaPath(String? value) {
  final path = value?.trim();
  if (path == null || path.isEmpty) return null;
  if (path.startsWith('file:')) {
    try {
      return Uri.parse(path).toFilePath();
    } on FormatException {
      return null;
    } on UnsupportedError {
      return null;
    }
  }
  if (path.contains('://') || path.startsWith('data:')) return null;
  return path;
}
