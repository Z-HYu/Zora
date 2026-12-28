/// Thread navigation shared by compact and desktop shells.
library;

import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:i18n/i18n.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/ui/components/components.dart';

import '../../../ui/widgets/app_toast.dart';
import '../run_providers.dart';
import '../state/thread_list_controller.dart';
import 'thread_list_tile.dart';

class ThreadListSidebar extends ConsumerStatefulWidget {
  final bool isSettingsOpen;
  final bool isSkillsOpen;
  final void Function(String) onThreadSelected;
  final void Function(String)? onThreadDeleted;
  final void Function(String id, String title) onThreadRenamed;
  final VoidCallback onNewChatTap;
  final VoidCallback onSettingsTap;
  final VoidCallback? onPluginsTap;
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
    this.onPluginsTap,
    required this.onSkillsTap,
    required this.onFormatTimeLabel,
    this.showChromeLinks = true,
  });

  @override
  ConsumerState<ThreadListSidebar> createState() => _ThreadListSidebarState();
}

class _ThreadListSidebarState extends ConsumerState<ThreadListSidebar> {
  String _searchQuery = '';
  bool _showArchived = false;
  final _exporting = <(int, String)>{};

  @override
  Widget build(BuildContext context) {
    final p = ZoraPalette.of(context);
    final c = p.colors;
    final strings = context.l10n;
    final desktop = widget.showChromeLinks;
    final (scope, threads, selectedId) = ref.watch(
      runProjectionProvider.select(
        (s) => (s.scope, s.workspace.threads, s.selectedThreadId),
      ),
    );
    final placements = ref.watch(threadListControllerProvider);
    final pinned = <Map<String, dynamic>>[];
    final recent = <Map<String, dynamic>>[];
    final archived = <Map<String, dynamic>>[];
    for (final thread in threads) {
      final title = thread['title']?.toString() ?? strings.runUnnamedChat;
      if (_searchQuery.isNotEmpty &&
          !title.toLowerCase().contains(_searchQuery)) {
        continue;
      }
      switch (placements[thread['id']]) {
        case ThreadPlacement.pinned:
          pinned.add(thread);
        case ThreadPlacement.archived:
          archived.add(thread);
        case null:
          recent.add(thread);
      }
    }

    Widget tile(Map<String, dynamic> thread) {
      final id = thread['id'] as String;
      final title = thread['title']?.toString() ?? strings.runUnnamedChat;
      return ThreadListTile(
        key: ValueKey((scope, id)),
        thread: thread,
        selected: selectedId == id && !widget.isSkillsOpen,
        compact: !desktop,
        placement: placements[id],
        date: widget.onFormatTimeLabel(thread['updated_at'] as int?),
        onSelect: () => widget.onThreadSelected(id),
        onPlacement: (placement) => ref
            .read(threadListControllerProvider.notifier)
            .toggle(scope, id, placement),
        onRename: (name) {
          if (scope == ref.read(runProjectionProvider).scope) {
            widget.onThreadRenamed(id, name);
          }
        },
        onRenameDialog: () => _renameThread(thread),
        onDelete: widget.onThreadDeleted == null
            ? null
            : () => _confirmDeleteThread(scope, thread),
        onExport: _exporting.contains((scope, id))
            ? null
            : () => _export(scope, id, title),
      );
    }

    final archivedOpen = _showArchived || _searchQuery.isNotEmpty;
    return Material(
      color: c.muted,
      child: Padding(
        padding: desktop
            ? const EdgeInsets.fromLTRB(0, 4, 4, 12)
            : const EdgeInsets.all(6),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _link(
                    p,
                    ZoraIcons.add,
                    strings.appNewChat,
                    onTap: widget.onNewChatTap,
                    primary: true,
                  ),
                  const SizedBox(height: 8),
                  ZoraField(
                    kind: ZoraFieldKind.search,
                    hint: desktop
                        ? strings.runSearchHistory
                        : strings.runSearchChats,
                    onChanged: (value) =>
                        setState(() => _searchQuery = value.toLowerCase()),
                  ),
                  if (desktop) ...[
                    const SizedBox(height: 10),
                    _link(
                      p,
                      ZoraIcons.plugins,
                      strings.runPlugins,
                      onTap: widget.onPluginsTap,
                    ),
                    const SizedBox(height: 2),
                    _link(
                      p,
                      ZoraIcons.skills,
                      strings.runManageSkills,
                      selected: widget.isSkillsOpen,
                      onTap: widget.onSkillsTap,
                    ),
                  ],
                  const SizedBox(height: 8),
                ],
              ),
            ),
            Divider(height: 1, color: p.controlOutline.withValues(alpha: .7)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 10,
                ),
                children: [
                  _heading(
                    p,
                    desktop ? strings.runRecentChats : strings.runChatHistory,
                    pinned.length + recent.length,
                  ),
                  for (final thread in pinned) tile(thread),
                  for (final thread in recent) tile(thread),
                  if (archived.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: _searchQuery.isEmpty
                          ? () => setState(() => _showArchived = !_showArchived)
                          : null,
                      child: _heading(
                        p,
                        strings.runArchivedChats,
                        archived.length,
                        expanded: archivedOpen,
                      ),
                    ),
                    if (archivedOpen)
                      for (final thread in archived) tile(thread),
                  ],
                ],
              ),
            ),
            if (desktop) ...[
              Divider(height: 1, color: p.controlOutline.withValues(alpha: .6)),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: _link(
                        p,
                        ZoraIcons.settings,
                        strings.appSystemSettings,
                        onTap: widget.onSettingsTap,
                        selected: widget.isSettingsOpen,
                        footer: true,
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: Size.zero,
                        visualDensity: VisualDensity.standard,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 2,
                        ),
                        backgroundColor: p.selectedFill.withValues(alpha: .7),
                        foregroundColor: c.foreground,
                        textStyle: ZoraPalette.label.copyWith(fontSize: 10.5),
                      ),
                      onPressed: () => AppToast.loading(
                        context,
                        strings.runOpeningSubscription,
                        title: 'Zora Plus',
                      ),
                      child: const Text('Plus'),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _link(
    ZoraPalette p,
    ZoraIcons icon,
    String label, {
    required VoidCallback? onTap,
    bool primary = false,
    bool selected = false,
    bool footer = false,
  }) {
    final c = p.colors;
    final ink = primary || selected ? c.foreground : c.mutedForeground;
    return TextButton(
      onPressed: onTap,
      style:
          TextButton.styleFrom(
            alignment: AlignmentDirectional.centerStart,
            backgroundColor: selected ? p.selectedFill : null,
            foregroundColor: ink,
            disabledForegroundColor: c.mutedForeground,
            visualDensity: VisualDensity.standard,
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(footer ? 8 : 12),
            ),
            padding: EdgeInsets.symmetric(
              horizontal: footer ? 8 : 10,
              vertical: footer ? 4 : 6,
            ),
            textStyle: ZoraPalette.label.copyWith(
              fontSize: primary
                  ? 13
                  : footer
                  ? 11.5
                  : 12.5,
              fontWeight: primary || selected
                  ? FontWeight.w500
                  : FontWeight.w400,
            ),
          ).copyWith(
            overlayColor: WidgetStatePropertyAll(p.dark ? c.card : p.container),
          ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: primary
            ? 8
            : footer
            ? 6
            : 10,
        children: [
          ZoraIcon(
            icon,
            size: footer ? 14 : 16,
            strokeWidth: primary ? 2 : 1.8,
            color: ink,
          ),
          Flexible(
            child: Text(label, overflow: TextOverflow.ellipsis, maxLines: 1),
          ),
        ],
      ),
    );
  }

  Widget _heading(ZoraPalette p, String title, int count, {bool? expanded}) {
    final ink = p.colors.mutedForeground;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
      child: Row(
        spacing: 6,
        children: [
          if (expanded != null)
            RotatedBox(
              quarterTurns: expanded ? 0 : 3,
              child: ZoraIcon(ZoraIcons.chevron, size: 12, color: ink),
            ),
          Expanded(
            child: Text(
              title,
              style: ZoraPalette.label.copyWith(fontSize: 10.5, color: ink),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Text(
            '$count',
            style: ZoraPalette.mono.copyWith(fontSize: 10.5, color: ink),
          ),
        ],
      ),
    );
  }

  Future<void> _export(int scope, String id, String title) async {
    final key = (scope, id);
    if (_exporting.contains(key)) return;
    setState(() => _exporting.add(key));
    final strings = context.l10n;
    try {
      final markdown = await ref
          .read(threadListControllerProvider.notifier)
          .markdown(scope, id, title, strings);
      if (!mounted || markdown == null) return;
      if (markdown.isEmpty) {
        AppToast.info(context, strings.runExportEmpty);
        return;
      }
      await FilePicker.saveFile(
        dialogTitle: strings.runExportMarkdown,
        fileName: 'zora-chat.md',
        bytes: utf8.encode(markdown),
      );
    } catch (_) {
      if (mounted && scope == ref.read(runProjectionProvider).scope) {
        AppToast.error(context, strings.runExportFailed);
      }
    } finally {
      if (mounted) setState(() => _exporting.remove(key));
    }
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

  Future<void> _confirmDeleteThread(
    int scope,
    Map<String, dynamic> thread,
  ) async {
    if (!mounted || scope != ref.read(runProjectionProvider).scope) return;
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
}
