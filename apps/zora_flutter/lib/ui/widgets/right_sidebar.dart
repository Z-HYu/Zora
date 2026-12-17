import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../agent_client/event_reducer.dart';
import '../../features/runs/widgets/run_media_panel.dart';
import '../../features/runs/widgets/run_trace_inspector.dart';
import '../right_sidebar_controller.dart';
import 'zora_icon_button.dart';

export '../right_sidebar_controller.dart';

extension SidebarPanelLabel on SidebarPanel {
  String get title => switch (this) {
    SidebarPanel.trace => '链路追踪',
    SidebarPanel.media => '媒体与附件面板',
    SidebarPanel.assistant => 'AI 对话助手',
    SidebarPanel.properties => '属性编辑',
    SidebarPanel.plugin => '插件面板',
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
class RightSidebarHost extends StatelessWidget {
  const RightSidebarHost({
    super.key,
    this.selectedRunId,
    this.timelineState,
    this.onAttach,
    this.onReveal,
  });

  final String? selectedRunId;
  final RunTimelineState? timelineState;
  final ValueChanged<List<PlatformFile>>? onAttach;
  final ValueChanged<String>? onReveal;

  @override
  Widget build(BuildContext context) {
    final sidebar = RightSidebar.of(context);
    if (!sidebar.isOpen) return const SizedBox.shrink();
    final panel = sidebar.panel;
    final key = PageStorageKey((panel, selectedRunId));
    final title = _PanelMenu(sidebar: sidebar);
    return switch (panel) {
      SidebarPanel.trace => RunTraceInspector(
        key: key,
        runId: selectedRunId,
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
                  tooltip: '收起侧栏',
                  size: 28,
                  onPressed: sidebar.close,
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(child: Builder(builder: sidebar.extensions[panel]!)),
        ],
      ),
    };
  }
}

class _PanelMenu extends StatelessWidget {
  const _PanelMenu({required this.sidebar});

  final RightSidebarController sidebar;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final current = sidebar.panel;
    return Align(
      alignment: Alignment.centerLeft,
      child: PopupMenuButton<SidebarPanel>(
        tooltip: '切换侧栏面板',
        position: PopupMenuPosition.under,
        offset: const Offset(0, 6),
        color: colors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: colors.border),
        ),
        onSelected: sidebar.show,
        itemBuilder: (context) => [
          for (final panel in sidebar.panels)
            PopupMenuItem(
              value: panel,
              height: 36,
              child: Row(
                children: [
                  Icon(panel.icon, size: 15, color: colors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      panel.title,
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
                  current.title,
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
