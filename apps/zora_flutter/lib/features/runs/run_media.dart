import '../../agent_client/event_reducer.dart';
import 'widgets/run_image_view.dart';
import 'widgets/timeline_builder.dart';

/// Session history uses the same attachment parsing and tool matching as chat.
class RunMedia {
  final List<RunImage> images;
  final List<MessageAttachment> files;
  final ProcessStep? generating;

  const RunMedia._(this.images, this.files, this.generating);

  factory RunMedia.fromTimeline(RunTimelineState state) {
    final images = <String, RunImage>{};
    final files = <MessageAttachment>[];
    final paths = <String>{};
    ProcessStep? generating;
    for (final item in buildTimelineItems(state)) {
      if (item is TimelineUserMessage) {
        for (final file in item.attachments) {
          final path = item.isRemote ? null : localMediaPath(file.path);
          if (path != null && !paths.add(path)) continue;
          if (path != null && file.isImage) {
            images[path] = RunImage(
              path: path,
              name: file.name,
              size: file.sizeLabel,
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
          if (step.toolName != 'image.generate' &&
              step.toolName != 'screen.capture') {
            continue;
          }
          if (step.toolName == 'image.generate' &&
              item.isRunning &&
              (step.status == ProcessStepStatus.pending ||
                  step.status == ProcessStepStatus.running)) {
            generating = step;
          }
          for (final image in step.images) {
            final path = localMediaPath(image.path);
            if (path == null) continue;
            paths.add(path);
            images[path] = RunImage(
              name: path.split(RegExp(r'[/\\]')).last,
              path: path,
              dimensions: image.width != null && image.height != null
                  ? '${image.width}×${image.height}'
                  : null,
              size: image.bytes == null ? null : mediaSize(image.bytes!),
            );
          }
        }
      }
    }
    return RunMedia._(images.values.toList(), files, generating);
  }

  /// Ignore streaming text and reasoning deltas. Rebuild after optimistic
  /// events are replaced or the current run is reloaded.
  static bool changed(RunTimelineState before, RunTimelineState after) {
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
      if (event.type.startsWith('run.') ||
          event.type.startsWith('tool.') && event.type != 'tool.args_delta') {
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
