import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:i18n/i18n.dart';
import 'package:zora_flutter/ui/components/components.dart';

import '../run_providers.dart';
import '../state/thread_list_controller.dart';

/// Actions for the row that opened the menu, independent of chat selection.
class ThreadActionMenu extends ConsumerWidget {
  const ThreadActionMenu({
    super.key,
    required this.id,
    required this.compact,
    required this.placement,
    required this.onPlacement,
    required this.onRename,
    required this.onExport,
    required this.onDelete,
  });

  static const width = 176.0;
  final String id;
  final bool compact;
  final ThreadPlacement? placement;
  final ValueChanged<ThreadPlacement> onPlacement;
  final VoidCallback onRename;
  final VoidCallback? onExport, onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ZoraPalette.of(context);
    final c = p.colors;
    final strings = context.l10n;
    final (renaming, deleting, creating, localOnly) = ref.watch(
      runProjectionProvider.select(
        (s) => (
          s.isBusy('thread.rename', id),
          s.isBusy('thread.delete', id),
          s.byThread[id]?.awaitingCreation == true,
          s.byThread[id]?.localOnly == true,
        ),
      ),
    );
    final canManage = !deleting && !creating;
    final canRename = canManage && !renaming;
    void pin() => onPlacement(ThreadPlacement.pinned);

    void shortcut(VoidCallback action) {
      MenuController.maybeOf(context)!.close();
      action();
    }

    Widget item(
      ZoraIcons icon,
      String label,
      VoidCallback? action, {
      String? keyHint,
    }) {
      final delete = icon == ZoraIcons.delete;
      final danger = p.tone(ZoraTone.danger);
      final ink = delete ? danger.ink : c.foreground;
      final tint = delete
          ? danger.ink
          : icon == ZoraIcons.pin
          ? c.primary
          : c.mutedForeground;
      return MenuItemButton(
        onPressed: action,
        style: ButtonStyle(
          visualDensity: VisualDensity.standard,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          minimumSize: WidgetStatePropertyAll(Size(0, compact ? 40 : 30)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          overlayColor: WidgetStatePropertyAll(
            delete ? danger.fill.withValues(alpha: .7) : p.low,
          ),
        ),
        child: Opacity(
          opacity: action == null ? ZoraPalette.disabledOpacity : 1,
          child: Row(
            spacing: 8,
            children: [
              ZoraIcon(icon, color: tint, size: 14, strokeWidth: 1.9),
              Expanded(
                child: Text(
                  label,
                  style: ZoraPalette.label.copyWith(
                    fontSize: 12,
                    fontWeight: delete ? FontWeight.w500 : FontWeight.w400,
                    color: ink,
                  ),
                ),
              ),
              if (keyHint != null && !compact)
                Text(
                  keyHint,
                  style: ZoraPalette.mono.copyWith(color: c.mutedForeground),
                ),
            ],
          ),
        ),
      );
    }

    return CallbackShortcuts(
      bindings: {
        if (canManage)
          const SingleActivator(LogicalKeyboardKey.keyP): () => shortcut(pin),
        if (canRename)
          const SingleActivator(LogicalKeyboardKey.keyR): () =>
              shortcut(onRename),
      },
      child: Focus(
        autofocus: true,
        skipTraversal: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            item(
              ZoraIcons.pin,
              placement == ThreadPlacement.pinned
                  ? strings.runUnpinChat
                  : strings.runPinChat,
              canManage ? pin : null,
              keyHint: 'P',
            ),
            const SizedBox(height: 2),
            item(
              ZoraIcons.rename,
              compact ? strings.runRenameChat : strings.runRename,
              canRename ? onRename : null,
              keyHint: 'R',
            ),
            const SizedBox(height: 2),
            item(
              ZoraIcons.download,
              strings.runExportMarkdown,
              canManage && !localOnly ? onExport : null,
            ),
            const SizedBox(height: 2),
            item(
              ZoraIcons.archive,
              placement == ThreadPlacement.archived
                  ? strings.runUnarchiveChat
                  : strings.runArchiveChat,
              canManage ? () => onPlacement(ThreadPlacement.archived) : null,
            ),
            if (onDelete != null) ...[
              Divider(height: 5, color: p.controlOutline.withValues(alpha: .6)),
              item(
                ZoraIcons.delete,
                compact ? strings.runDeleteChat : strings.runDeleteConversation,
                canManage ? onDelete : null,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
