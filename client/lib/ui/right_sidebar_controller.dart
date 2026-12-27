import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../agent_client/models.dart';
import '../features/runs/tool_presentation.dart';

part 'right_sidebar_controller.g.dart';

enum SidebarPanel { trace, media, assistant, properties, plugin }

typedef SidebarState = ({SidebarPanel panel, bool isOpen, bool isPinned});

/// One auto-disposed panel selection per shell. The shell forwards only the
/// selected thread's live tool effect from the existing Runtime projection.
@riverpod
class RightSidebarController extends _$RightSidebarController {
  String? _threadId;
  String? _lastEventId;

  @override
  SidebarState build(Object owner) =>
      (panel: SidebarPanel.trace, isOpen: true, isPinned: false);

  /// Manually opening a panel also pins it on narrow desktop layouts.
  void show(SidebarPanel value) {
    state = (panel: value, isOpen: true, isPinned: true);
  }

  /// Keeps the selected panel for the next explicit open.
  void close() {
    state = (panel: state.panel, isOpen: false, isPinned: false);
  }

  /// Establishes a baseline on selection. A replay, a history refresh and a
  /// repeated effect cannot reopen the panel or override a manual selection.
  void observeThread(String? id, ZoraEvent? latestLiveTool) {
    final changed = _threadId != id;
    _threadId = id;
    if (changed) _lastEventId = null;
    if (id == null ||
        latestLiveTool == null ||
        latestLiveTool.isReplay ||
        latestLiveTool.threadId != id ||
        latestLiveTool.type != 'tool.requested' ||
        _lastEventId == latestLiveTool.eventId) {
      return;
    }
    _lastEventId = latestLiveTool.eventId;
    if (changed || !state.isOpen || state.panel != SidebarPanel.trace) return;
    final payload = latestLiveTool.payload;
    if (payload is Map &&
        ToolPresentation.forName(payload['tool_name']) ==
            ToolPresentation.imageGeneration) {
      state = (
        panel: SidebarPanel.media,
        isOpen: true,
        isPinned: state.isPinned,
      );
    }
  }
}

/// Exposes the shell's identity and UI builders to descendants. Provider state
/// never owns widget builders, contexts or Runtime event subscriptions.
class RightSidebar extends InheritedWidget {
  const RightSidebar({
    super.key,
    required this.owner,
    this.extensions = const {},
    required super.child,
  });

  final Object owner;
  final Map<SidebarPanel, WidgetBuilder> extensions;

  static RightSidebar scopeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RightSidebar>()!;

  /// Lets an extension open a panel even if its host is currently collapsed.
  static RightSidebarController of(BuildContext context) =>
      ProviderScope.containerOf(
        context,
        listen: false,
      ).read(rightSidebarControllerProvider(scopeOf(context).owner).notifier);

  @override
  bool updateShouldNotify(RightSidebar oldWidget) =>
      owner != oldWidget.owner || extensions != oldWidget.extensions;
}
