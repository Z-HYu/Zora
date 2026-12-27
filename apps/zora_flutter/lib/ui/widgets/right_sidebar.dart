import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:zora_flutter/l10n/l10n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zora_flutter/ui/components/components.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../agent_client/event_reducer.dart';
import '../../features/runs/widgets/run_media_panel.dart';
import '../../features/runs/widgets/run_trace_inspector.dart';
import '../right_sidebar_controller.dart';

export '../right_sidebar_controller.dart';

extension SidebarPanelLabel on SidebarPanel {
  String title(BuildContext context) => switch (this) {
    SidebarPanel.trace => context.l10n.appTrace,
    SidebarPanel.media => context.l10n.appMedia,
    SidebarPanel.assistant => context.l10n.appChatAssistant,
    SidebarPanel.properties => context.l10n.appProperties,
    SidebarPanel.plugin => context.l10n.appPluginPanel,
  };

  IconData get icon => switch (this) {
    SidebarPanel.trace => Icons.account_tree_outlined,
    SidebarPanel.media => Icons.photo_library_outlined,
    SidebarPanel.assistant => Icons.auto_awesome_outlined,
    SidebarPanel.properties => Icons.tune_rounded,
    SidebarPanel.plugin => Icons.extension_outlined,
  };
}

/// Build only the visible panel. In particular, a hidden trace should not
/// compile spans on every streaming delta, or a hidden gallery accept drops.
class RightSidebarHost extends ConsumerWidget {
  const RightSidebarHost({
    super.key,
    this.selectedThreadId,
    this.preferredPanel,
    this.timelineState,
    this.onAttach,
    this.onReveal,
  });

  final String? selectedThreadId;
  final SidebarPanel? preferredPanel;
  final RunTimelineState? timelineState;
  final ValueChanged<List<PlatformFile>>? onAttach;
  final ValueChanged<String>? onReveal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scope = RightSidebar.scopeOf(context);
    final provider = rightSidebarControllerProvider(scope.owner);
    final state = ref.watch(provider);
    if (!state.isOpen) return const SizedBox.shrink();
    final sidebar = ref.read(provider.notifier);
    final panels = SidebarPanel.values.where(
      (p) =>
          p == SidebarPanel.trace ||
          p == SidebarPanel.media ||
          scope.extensions.containsKey(p),
    );
    final selected = state.isPinned
        ? state.panel
        : preferredPanel ?? state.panel;
    final panel = panels.contains(selected) ? selected : SidebarPanel.trace;
    final key = PageStorageKey((panel, selectedThreadId));
    final title = _PanelMenu(sidebar: sidebar, current: panel, panels: panels);
    return switch (panel) {
      SidebarPanel.trace => RunTraceInspector(
        key: key,
        runId: timelineState?.displayRunId,
        timelineState: timelineState,
        panelTitle: title,
        onClose: sidebar.close,
      ),
      SidebarPanel.media => RunMediaPanel(
        key: key,
        title: title,
        timeline: timelineState ?? const RunTimelineState(),
        onAttach: onAttach,
        onReveal: onReveal,
        onClose: sidebar.close,
      ),
      _ => Column(
        key: key,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
            child: Row(
              children: [
                Expanded(child: title),
                ZoraIconButton(
                  icon: Icons.chevron_right_rounded,
                  tooltip: context.l10n.appCollapse,
                  size: 28,
                  onPressed: sidebar.close,
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(child: Builder(builder: scope.extensions[panel]!)),
        ],
      ),
    };
  }
}

class _PanelMenu extends StatelessWidget {
  const _PanelMenu({
    required this.sidebar,
    required this.current,
    required this.panels,
  });

  final Iterable<SidebarPanel> panels;

  final SidebarPanel current;

  final RightSidebarController sidebar;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: ZoraPopover<SidebarPanel>(
        tooltip: context.l10n.appSwitchPanel,
        onSelected: sidebar.show,
        itemBuilder: (context) => [
          for (final panel in panels)
            PopupMenuItem(
              value: panel,
              height: 36,
              child: Row(
                children: [
                  Icon(panel.icon, size: 15, color: colors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      panel.title(context),
                      style: TextStyle(fontSize: 12, color: colors.foreground),
                    ),
                  ),
                  if (panel == current)
                    Icon(Icons.check_rounded, size: 15, color: colors.primary),
                ],
              ),
            ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  current.title(context),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: colors.foreground,
                  ),
                ),
              ),
              const SizedBox(width: 3),
              Icon(
                Icons.expand_more_rounded,
                size: 16,
                color: colors.mutedForeground,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
