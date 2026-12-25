import 'package:flutter/widgets.dart';

import '../agent_client/event_reducer.dart';
import '../features/runs/tool_presentation.dart';

enum SidebarPanel { trace, media, assistant, properties, plugin }

/// One controller per shell. Only registered extensions appear in the menu.
class RightSidebarController extends ChangeNotifier {
  RightSidebarController({
    Map<SidebarPanel, WidgetBuilder> extensions = const {},
  }) : _extensions = Map.unmodifiable(extensions);

  Map<SidebarPanel, WidgetBuilder> _extensions;
  Map<SidebarPanel, WidgetBuilder> get extensions => _extensions;
  SidebarPanel _panel = SidebarPanel.trace;
  bool _open = true;
  bool _pinned = false;

  SidebarPanel get panel => _panel;
  bool get isOpen => _open;
  bool get isPinned => _pinned;
  Iterable<SidebarPanel> get panels => SidebarPanel.values.where(
    (p) =>
        p == SidebarPanel.trace ||
        p == SidebarPanel.media ||
        extensions.containsKey(p),
  );

  void updateExtensions(Map<SidebarPanel, WidgetBuilder> builders) {
    _extensions = Map.unmodifiable(builders);
    if (!panels.contains(_panel)) _panel = SidebarPanel.trace;
    notifyListeners();
  }

  void show(SidebarPanel value) {
    if (!panels.contains(value)) {
      throw ArgumentError.value(value, 'value', 'Panel has no builder');
    }
    if (_open && _pinned && _panel == value) return;
    _panel = value;
    _open = true;
    _pinned = true;
    notifyListeners();
  }

  void close() {
    if (!_open) return;
    _open = false;
    _pinned = false;
    notifyListeners();
  }

  String? _threadId;
  int _cursor = 0;
  String? _lastEventId;

  /// Observe the already reduced timeline. Selecting a buffered thread establishes
  /// a baseline, and only a new live request can move focus away from trace.
  void observeThread(String? threadId, RunTimelineState? timeline) {
    final events = (timeline ?? const RunTimelineState()).events;
    final appended =
        threadId == _threadId &&
        events.length >= _cursor &&
        (_cursor == 0 || events[_cursor - 1].eventId == _lastEventId);
    final start = _cursor;
    _cursor = events.length;
    _threadId = threadId;
    _lastEventId = events.lastOrNull?.eventId;
    if (!appended || !_open || _panel != SidebarPanel.trace) return;
    for (var i = start; i < events.length; i++) {
      final event = events[i];
      if (!event.isReplay &&
          event.type == 'tool.requested' &&
          event.payload is Map &&
          ToolPresentation.forName(event.payload['tool_name']) ==
              ToolPresentation.imageGeneration) {
        _panel = SidebarPanel.media;
        // Automatic selection must not force a collapsed narrow layout open.
        notifyListeners();
        return;
      }
    }
  }
}

/// Descendants can open a panel even when the right-hand card is unmounted.
class RightSidebar extends InheritedNotifier<RightSidebarController> {
  const RightSidebar({
    super.key,
    required RightSidebarController controller,
    required super.child,
  }) : super(notifier: controller);

  static RightSidebarController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RightSidebar>()!.notifier!;
}
