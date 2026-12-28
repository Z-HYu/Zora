import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:i18n/i18n.dart';
import 'package:zora_flutter/ui/components/components.dart';

import '../run_providers.dart';
import '../state/thread_list_controller.dart';
import '../state/workspace_models.dart';
import 'thread_action_menu.dart';

/// A session row owns its hover, menu and editor across changes in list order.
class ThreadListTile extends StatefulWidget {
  const ThreadListTile({
    super.key,
    required this.thread,
    required this.selected,
    required this.compact,
    required this.placement,
    required this.date,
    required this.onSelect,
    required this.onPlacement,
    required this.onRename,
    required this.onRenameDialog,
    required this.onExport,
    required this.onDelete,
  });

  final Map<String, dynamic> thread;
  final bool selected, compact;
  final ThreadPlacement? placement;
  final String date;
  final VoidCallback onSelect, onRenameDialog;
  final VoidCallback? onDelete, onExport;
  final ValueChanged<ThreadPlacement> onPlacement;
  final ValueChanged<String> onRename;

  @override
  State<ThreadListTile> createState() => _ThreadListTileState();
}

class _ThreadListTileState extends State<ThreadListTile> {
  bool _hovered = false;
  bool _focused = false;
  bool _editing = false;

  bool get _pinned => widget.placement == ThreadPlacement.pinned;

  void _rename() {
    if (!mounted) return;
    if (widget.compact) return widget.onRenameDialog();
    setState(() {
      _hovered = false;
      _focused = false;
      _editing = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = ZoraPalette.of(context);
    final c = p.colors;
    final summary = RunSummary(widget.thread);
    final title = summary.title ?? context.l10n.runUnnamedChat;
    final label = ZoraPalette.label.copyWith(
      fontSize: 11.5,
      fontWeight: widget.selected || _pinned
          ? FontWeight.w500
          : FontWeight.w400,
      color: c.foreground,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: _editing
          ? _editor(title, label, p)
          : MenuAnchor(
              crossAxisUnconstrained: false,
              alignmentOffset: const Offset(-ThreadActionMenu.width, 6),
              style: MenuStyle(
                visualDensity: VisualDensity.standard,
                alignment: AlignmentDirectional.bottomEnd,
                fixedSize: const WidgetStatePropertyAll(
                  Size.fromWidth(ThreadActionMenu.width),
                ),
                backgroundColor: WidgetStatePropertyAll(c.popover),
                surfaceTintColor: const WidgetStatePropertyAll(
                  Colors.transparent,
                ),
                padding: const WidgetStatePropertyAll(EdgeInsets.all(7)),
                elevation: const WidgetStatePropertyAll(12),
                shadowColor: WidgetStatePropertyAll(
                  Colors.black.withValues(alpha: .32),
                ),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    side: BorderSide(color: p.controlOutline),
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
              menuChildren: [
                ThreadActionMenu(
                  id: widget.thread['id'] as String,
                  compact: widget.compact,
                  placement: widget.placement,
                  onPlacement: widget.onPlacement,
                  onRename: _rename,
                  onDelete: widget.onDelete,
                  onExport: widget.onExport,
                ),
              ],
              builder: (context, menu, _) =>
                  _row(p, menu, summary, title, label),
            ),
    );
  }

  Widget _row(
    ZoraPalette p,
    MenuController menu,
    RunSummary summary,
    String title,
    TextStyle label,
  ) {
    final c = p.colors;
    final highlighted = _hovered || _focused || menu.isOpen;
    final fill = widget.selected
        ? p.selectedFill
        : _pinned
        ? p.selectedFill.withValues(alpha: .6)
        : (p.dark ? c.card : p.container).withValues(
            alpha: highlighted ? 1 : 0,
          );
    final showActions = widget.compact || widget.selected || highlighted;

    final content = Row(
      children: [
        if (_pinned)
          ZoraIcon(ZoraIcons.pin, size: 12, color: c.primary)
        else
          _status(p, summary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 4),
        if (showActions)
          Semantics(
            expanded: menu.isOpen,
            child: ZoraIconButton(
              glyph: ZoraIcons.more,
              tooltip: context.l10n.runChatActions,
              size: widget.compact ? 32 : 20,
              iconSize: 14,
              hoverColor: c.card,
              activeColor: c.foreground,
              isActive: menu.isOpen || widget.selected,
              onPressed: () => menu.isOpen ? menu.close() : menu.open(),
            ),
          )
        else
          Text(
            _pinned ? context.l10n.runPinned : widget.date,
            style: ZoraPalette.mono.copyWith(
              color: _pinned ? c.primary : c.mutedForeground,
            ),
          ),
      ],
    );

    return Focus(
      canRequestFocus: false,
      onFocusChange: (v) => setState(() => _focused = v),
      child: Semantics(
        selected: widget.selected,
        child: Material(
          color: fill,
          shape: const StadiumBorder(),
          child: InkWell(
            onTap: () {
              if (menu.isOpen) menu.close();
              widget.onSelect();
            },
            onHover: (v) => setState(() => _hovered = v),
            customBorder: const StadiumBorder(),
            hoverColor: Colors.transparent,
            child: Container(
              constraints: const BoxConstraints(minHeight: 32),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: content,
            ),
          ),
        ),
      ),
    );
  }

  Widget _status(ZoraPalette p, RunSummary summary) {
    final color = switch (summary.status) {
      RunStatus.failed => p.tone(ZoraTone.danger).ink,
      RunStatus.waitingForApproval ||
      RunStatus.paused ||
      RunStatus.waitingForUserInput => p.tone(ZoraTone.warning).ink,
      RunStatus.completed || RunStatus.running => p.colors.primary,
      _
          when summary.label == 'dispatch_failed' ||
              summary.label == 'rejected' =>
        p.tone(ZoraTone.danger).ink,
      _ => p.colors.mutedForeground,
    };
    return Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
    );
  }

  Widget _editor(String title, TextStyle style, ZoraPalette p) {
    void cancel() => setState(() => _editing = false);
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): cancel},
      child: TextFormField(
        autofocus: true,
        initialValue: title,
        style: style,
        onTapOutside: (_) => cancel(),
        onFieldSubmitted: (value) {
          cancel();
          final text = value.trim();
          if (text.isNotEmpty && text != title) widget.onRename(text);
        },
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: p.colors.card,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 6,
          ),
          suffixText: '↵',
          suffixStyle: ZoraPalette.mono.copyWith(color: p.colors.primary),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(999),
            borderSide: BorderSide(color: p.colors.primary),
          ),
        ),
      ),
    );
  }
}
