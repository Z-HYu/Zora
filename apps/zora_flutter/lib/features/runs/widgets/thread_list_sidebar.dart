/// Thread navigation shared by compact and desktop shells.
library;

import 'package:zora_flutter/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zora_flutter/ui/components/components.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../ui/widgets/app_toast.dart';
import '../run_providers.dart';
import '../state/workspace_models.dart';

class ThreadListSidebar extends ConsumerStatefulWidget {
  final bool isSettingsOpen;
  final bool isSkillsOpen;
  final void Function(String) onThreadSelected;
  final void Function(String)? onThreadDeleted;
  final void Function(String id, String title) onThreadRenamed;
  final VoidCallback onNewChatTap;
  final VoidCallback onSettingsTap;
  final VoidCallback onSkillsTap;
  final String Function(int?) onFormatTimeLabel;

  /// Compact Control 底栏已有技能/设置入口时关掉侧栏重复链接。
  final bool showChromeLinks;

  const ThreadListSidebar({
    super.key,
    required this.isSettingsOpen,
    required this.isSkillsOpen,
    required this.onThreadSelected,
    this.onThreadDeleted,
    required this.onThreadRenamed,
    required this.onNewChatTap,
    required this.onSettingsTap,
    required this.onSkillsTap,
    required this.onFormatTimeLabel,
    this.showChromeLinks = true,
  });

  @override
  ConsumerState<ThreadListSidebar> createState() => _ThreadListSidebarState();
}

class _ThreadListSidebarState extends ConsumerState<ThreadListSidebar> {
  String _searchQuery = '';
  final Map<String, bool> _folderExpanded = {
    'zora': true,
    'test': true,
    'security': true,
  };

  String? _hoveredThreadId;

  String? _hoveredToolLink;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final sidebarBg = theme.colorScheme.muted;
    final borderColor = theme.colorScheme.border;
    final headingColor = theme.colorScheme.mutedForeground;
    final activeTextColor = theme.colorScheme.foreground;
    final inactiveTextColor = theme.colorScheme.mutedForeground;

    final (threads, selectedId) = ref.watch(
      runProjectionProvider.select(
        (s) => (s.workspace.threads, s.selectedThreadId),
      ),
    );

    // Group threads dynamically
    final filteredThreads = threads.where((r) {
      if (_searchQuery.isEmpty) return true;
      final title = r['title']?.toString().toLowerCase() ?? '';
      return title.contains(_searchQuery.toLowerCase());
    }).toList();

    final securityThreads = filteredThreads
        .where((r) => RunSummary(r).status == RunStatus.waitingForApproval)
        .toList();
    final cleanupThreads = filteredThreads
        .where(
          (r) =>
              RunSummary(r).status != RunStatus.waitingForApproval &&
              ((r['title']?.toString().toLowerCase().contains('测试') ?? false) ||
                  (r['title']?.toString().toLowerCase().contains('清理') ??
                      false) ||
                  (r['title']?.toString().toLowerCase().contains('clean') ??
                      false) ||
                  (r['title']?.toString().toLowerCase().contains('test') ??
                      false)),
        )
        .toList();
    final coreThreads = filteredThreads
        .where(
          (r) =>
              RunSummary(r).status != RunStatus.waitingForApproval &&
              !cleanupThreads.contains(r),
        )
        .toList();

    final isHomeActive =
        selectedId == null && !widget.isSettingsOpen && !widget.isSkillsOpen;

    return Container(
      color: sidebarBg,
      child: Column(
        children: [
          // Sidebar top tools: New chat, search task input, plugin/automation buttons
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Column(
              children: [
                SizedBox(
                  width: double.infinity,
                  child: ZoraButton(
                    variant: isHomeActive
                        ? ZoraButtonVariant.outline
                        : ZoraButtonVariant.ghost,
                    onPressed: widget.onNewChatTap,
                    child: Row(
                      children: [
                        const Icon(Icons.add, size: 16),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            context.l10n.runNewChat,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                ZoraField(
                  kind: ZoraFieldKind.search,
                  hint: context.l10n.runSearchChats,
                  onChanged: (value) => setState(() => _searchQuery = value),
                ),
                if (widget.showChromeLinks) ...[
                  const SizedBox(height: 12),
                  _buildSidebarToolLink(
                    Icons.explore_outlined,
                    context.l10n.runPlugins,
                    activeTextColor,
                    onTap: () {},
                  ),
                  const SizedBox(height: 2),
                  _buildSidebarToolLink(
                    Icons.extension_outlined,
                    context.l10n.runManageSkills,
                    widget.isSkillsOpen
                        ? theme.colorScheme.primary
                        : activeTextColor,
                    selected: widget.isSkillsOpen,
                    onTap: widget.onSkillsTap,
                  ),
                  const SizedBox(height: 2),
                  _buildSidebarToolLink(
                    Icons.bolt_outlined,
                    context.l10n.runAutomations,
                    activeTextColor,
                    onTap: () {},
                  ),
                ],
              ],
            ),
          ),

          Divider(
            height: 1,
            indent: 12,
            endIndent: 12,
            color: borderColor.withValues(alpha: 0.45),
          ),

          // Projects/Threads list tree folder accordion
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          context.l10n.runChatHistory,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: headingColor,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.muted,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          context.l10n.runLocal,
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                            color: headingColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // Folder 1: Zora Core Threads
                _buildFolderSection(
                  'zora',
                  context.l10n.runCoreChats,
                  coreThreads,
                  selectedId,
                ),
                const SizedBox(height: 8),

                // Folder 2: Cleanup Tasks
                _buildFolderSection(
                  'test',
                  context.l10n.runCleanupTasks,
                  cleanupThreads,
                  selectedId,
                ),
                const SizedBox(height: 8),

                // Folder 3: Security Approvals
                _buildFolderSection(
                  'security',
                  context.l10n.runSecurityApprovals,
                  securityThreads,
                  selectedId,
                ),
              ],
            ),
          ),

          if (widget.showChromeLinks)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 12),
              child: Column(
                children: [
                  OverflowBar(
                    alignment: MainAxisAlignment.spaceBetween,
                    spacing: 4,
                    overflowSpacing: 4,
                    children: [
                      Material(
                        color: theme.colorScheme.card.withValues(alpha: 0),
                        child: InkWell(
                          onTap: widget.onSettingsTap,
                          mouseCursor: SystemMouseCursors.click,
                          borderRadius: BorderRadius.circular(999),
                          hoverColor: theme.colorScheme.accent.withValues(
                            alpha: 0.65,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 6,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.settings_outlined,
                                  size: 14,
                                  color: inactiveTextColor,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    context.l10n.runSystemSettings,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                      color: inactiveTextColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Material(
                        color: theme.colorScheme.primary.withValues(alpha: 0),
                        child: InkWell(
                          onTap: () {
                            AppToast.loading(
                              context,
                              context.l10n.runOpeningSubscription,
                              title: 'Zora Plus',
                            );
                          },
                          mouseCursor: SystemMouseCursors.click,
                          borderRadius: BorderRadius.circular(999),
                          hoverColor: theme.colorScheme.primary.withValues(
                            alpha: 0.16,
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary.withValues(
                                alpha: 0.1,
                              ),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: theme.colorScheme.primary.withValues(
                                  alpha: 0.22,
                                ),
                              ),
                            ),
                            child: Text(
                              context.l10n.runUpgradePlus,
                              style: TextStyle(
                                fontSize: 10,
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSidebarToolLink(
    IconData icon,
    String label,
    Color activeColor, {
    required VoidCallback onTap,
    bool selected = false,
  }) {
    final theme = ShadTheme.of(context);
    final isHovered = _hoveredToolLink == label;

    return MouseRegion(
      onEnter: (_) => setState(() => _hoveredToolLink = label),
      onExit: (_) => setState(() => _hoveredToolLink = null),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? theme.colorScheme.accent
                : isHovered
                ? theme.colorScheme.accent.withValues(alpha: 0.72)
                : theme.colorScheme.accent.withValues(alpha: 0.0),
            borderRadius: BorderRadius.circular(selected ? 12 : 999),
          ),
          child: Row(
            children: [
              Icon(icon, size: 15, color: activeColor),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                    color: selected
                        ? theme.colorScheme.foreground
                        : activeColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFolderSection(
    String key,
    String title,
    List<Map<String, dynamic>> threads,
    String? selectedId,
  ) {
    final isExpanded = _folderExpanded[key] ?? true;

    return Column(
      children: [
        _buildFolderHeader(key, title, threads.length),
        if (isExpanded)
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 2),
            child: Column(
              children: threads
                  .map((thread) => _buildThreadItem(thread, selectedId))
                  .toList(),
            ),
          ),
      ],
    );
  }

  Widget _buildFolderHeader(String key, String title, int count) {
    final isExpanded = _folderExpanded[key] ?? true;
    final theme = ShadTheme.of(context);
    final headingColor = theme.colorScheme.mutedForeground;
    final labelColor = theme.colorScheme.foreground;

    return InkWell(
      onTap: () {
        setState(() {
          _folderExpanded[key] = !isExpanded;
        });
      },
      mouseCursor: SystemMouseCursors.click,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_down
                        : Icons.keyboard_arrow_right,
                    size: 14,
                    color: headingColor,
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    isExpanded
                        ? Icons.folder_open_outlined
                        : Icons.folder_outlined,
                    size: 14,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: labelColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Text('$count', style: TextStyle(fontSize: 10, color: headingColor)),
          ],
        ),
      ),
    );
  }

  Future<void> _renameThread(Map<String, dynamic> thread) async {
    final scope = ref.read(runProjectionProvider).scope;
    String title = thread['title'] as String? ?? '';
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.runRenameChat),
        content: TextFormField(
          autofocus: true,
          initialValue: title,
          onChanged: (value) => title = value,
          onFieldSubmitted: (value) => Navigator.of(ctx).pop(value),
        ),
        actions: [
          ZoraButton(
            variant: ZoraButtonVariant.ghost,
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(context.l10n.runCancel),
          ),
          ZoraButton(
            onPressed: () => Navigator.of(ctx).pop(title),
            child: Text(context.l10n.runSave),
          ),
        ],
      ),
    );
    if (result != null &&
        mounted &&
        scope == ref.read(runProjectionProvider).scope) {
      widget.onThreadRenamed(thread['id'] as String, result);
    }
  }

  Future<void> _confirmDeleteThread(Map<String, dynamic> thread) async {
    final scope = ref.read(runProjectionProvider).scope;
    final id = thread['id']?.toString();
    if (id == null || widget.onThreadDeleted == null) return;
    final title = thread['title']?.toString() ?? context.l10n.runUnnamedChat;
    final theme = ShadTheme.of(context);
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          title: Text(
            context.l10n.runConfirmDelete,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          content: Text(
            context.l10n.runDeleteWarning(title),
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: theme.colorScheme.mutedForeground,
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          actions: [
            ZoraButton(
              variant: ZoraButtonVariant.ghost,
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(context.l10n.runCancel),
            ),
            ZoraButton(
              variant: ZoraButtonVariant.danger,
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(context.l10n.runDeleteConfirm),
            ),
          ],
        );
      },
    );
    if (ok == true &&
        mounted &&
        scope == ref.read(runProjectionProvider).scope) {
      widget.onThreadDeleted!(id);
    }
  }

  Widget _buildThreadItem(Map<String, dynamic> thread, String? selectedId) {
    final isSelected = thread['id'] == selectedId;
    final theme = ShadTheme.of(context);
    final textSelected = theme.colorScheme.primary;
    final textNormal = theme.colorScheme.mutedForeground;
    final isHovered = thread['id'] == _hoveredThreadId;
    final itemBg = isSelected
        ? theme.colorScheme.primary.withValues(alpha: 0.14)
        : (isHovered
              ? theme.colorScheme.accent.withValues(alpha: 0.65)
              : theme.colorScheme.accent.withValues(alpha: 0.0));

    final summary = RunSummary(thread);
    final bulletColor = switch (summary.status) {
      RunStatus.running => Colors.blue,
      RunStatus.paused => Colors.orange,
      RunStatus.completed => Colors.green,
      RunStatus.waitingForApproval => Colors.amber,
      RunStatus.failed => Colors.red,
      _
          when summary.label == 'dispatch_failed' ||
              summary.label == 'rejected' =>
        Colors.red,
      _ => Colors.grey,
    };

    // One hover background only (AnimatedContainer). No Material/InkWell splash.
    return MouseRegion(
      onEnter: (_) => setState(() => _hoveredThreadId = thread['id'] as String),
      onExit: (_) => setState(() => _hoveredThreadId = null),
      cursor: SystemMouseCursors.click,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        width: double.infinity,
        margin: const EdgeInsets.symmetric(vertical: 1.5),
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 10),
        decoration: BoxDecoration(
          color: itemBg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.onThreadSelected(thread['id'] as String),
                child: Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: bulletColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        thread['title']?.toString() ??
                            context.l10n.runUnnamedChat,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: isSelected
                              ? FontWeight.w600
                              : FontWeight.normal,
                          color: isSelected ? textSelected : textNormal,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (isHovered || isSelected || !widget.showChromeLinks)
              Consumer(
                builder: (context, ref, _) {
                  final id = thread['id'] as String;
                  final (renaming, deleting, creating) = ref.watch(
                    runProjectionProvider.select(
                      (s) => (
                        s.isBusy('thread.rename', id),
                        s.isBusy('thread.delete', id),
                        s.byThread[id]?.awaitingCreation == true,
                      ),
                    ),
                  );
                  return PopupMenuButton<String>(
                    tooltip: context.l10n.runChatActions,
                    onSelected: (action) {
                      if (action == 'rename') _renameThread(thread);
                      if (action == 'delete') _confirmDeleteThread(thread);
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        enabled: !renaming && !deleting && !creating,
                        value: 'rename',
                        child: Text(context.l10n.runRenameChat),
                      ),
                      if (widget.onThreadDeleted != null)
                        PopupMenuItem(
                          enabled: !deleting && !creating,
                          value: 'delete',
                          child: Text(context.l10n.runDeleteChat),
                        ),
                    ],
                    child: const Padding(
                      padding: EdgeInsets.only(left: 6),
                      child: Icon(Icons.more_horiz, size: 16),
                    ),
                  );
                },
              )
            else
              Text(
                widget.onFormatTimeLabel(thread['updated_at'] as int?),
                style: TextStyle(
                  fontSize: 9,
                  color: theme.colorScheme.mutedForeground,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
