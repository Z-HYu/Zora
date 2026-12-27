import 'package:flutter/material.dart';
import 'package:zora_flutter/l10n/l10n.dart';

import 'palette.dart';

class ZoraFilterChip extends StatelessWidget {
  const ZoraFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = ZoraPalette.of(context);
    final c = p.colors;
    return Semantics(
      selected: selected,
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          animationDuration: ZoraPalette.duration,
          minimumSize: const Size(0, 26),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: const StadiumBorder(),
          backgroundColor: selected ? p.selectedFill : p.low,
          side: selected ? BorderSide.none : BorderSide(color: c.border),
          foregroundColor: selected ? c.accentForeground : c.mutedForeground,
          textStyle: ZoraPalette.label.copyWith(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
          ),
        ),
        child: Text(label),
      ),
    );
  }
}

class ZoraRemovableChip extends StatelessWidget {
  const ZoraRemovableChip({
    super.key,
    required this.label,
    required this.onDeleted,
  });
  final String label;
  final VoidCallback onDeleted;
  @override
  Widget build(BuildContext context) {
    final p = ZoraPalette.of(context);
    return InputChip(
      backgroundColor: p.container,
      shape: const StadiumBorder(),
      side: BorderSide(color: p.colors.border),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
      labelStyle: TextStyle(fontSize: 12, color: p.colors.foreground),
      label: Text(label, overflow: TextOverflow.ellipsis, maxLines: 1),
      deleteIcon: Icon(Icons.close, size: 14, color: p.colors.mutedForeground),
      deleteButtonTooltipMessage: context.l10n.appRemove,
      onDeleted: onDeleted,
    );
  }
}

class ZoraSegments<T> extends StatelessWidget {
  const ZoraSegments({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.icons = const {},
  });
  final Map<T, String> options;
  final Map<T, IconData> icons;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = ZoraPalette.of(context);
    final c = p.colors;
    Widget segment(T key, String label) {
      final active = value == key;
      return Semantics(
        selected: active,
        child: Material(
          color: active ? c.card : p.container,
          shape: const StadiumBorder(),
          shadowColor: Colors.black26,
          elevation: active ? 1 : 0,
          child: InkWell(
            onTap: () => onChanged(key),
            customBorder: const StadiumBorder(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  if (icons[key] case final icon?)
                    Icon(
                      icon,
                      size: 14,
                      color: active ? c.primary : c.mutedForeground,
                    ),
                  Text(
                    label,
                    style: ZoraPalette.label.copyWith(
                      fontSize: 12.5,
                      color: active ? c.foreground : c.mutedForeground,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: p.container,
        shape: StadiumBorder(
          side: BorderSide(color: c.border.withValues(alpha: .8)),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.all(4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            for (final entry in options.entries)
              segment(entry.key, entry.value),
          ],
        ),
      ),
    );
  }
}

class ZoraTabs extends StatelessWidget {
  const ZoraTabs({super.key, required this.labels, this.controller});
  final List<String> labels;
  final TabController? controller;
  @override
  Widget build(BuildContext context) {
    final c = ZoraPalette.of(context).colors;
    return TabBar(
      controller: controller,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      labelColor: c.primary,
      unselectedLabelColor: c.mutedForeground,
      dividerColor: c.border,
      labelStyle: ZoraPalette.label.copyWith(fontWeight: FontWeight.w600),
      unselectedLabelStyle: ZoraPalette.label.copyWith(
        fontWeight: FontWeight.w400,
      ),
      indicatorSize: TabBarIndicatorSize.label,
      indicatorColor: c.primary,
      indicatorWeight: 2,
      labelPadding: const EdgeInsets.symmetric(horizontal: 10),
      tabs: [for (final label in labels) Tab(height: 36, text: label)],
    );
  }
}

class ZoraPopover<T> extends StatelessWidget {
  const ZoraPopover({
    super.key,
    required this.child,
    required this.itemBuilder,
    required this.onSelected,
    required this.tooltip,
    this.enabled = true,
  });
  final Widget child;
  final PopupMenuItemBuilder<T> itemBuilder;
  final ValueChanged<T> onSelected;
  final String tooltip;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final p = ZoraPalette.of(context);
    final c = p.colors;
    return PopupMenuTheme(
      data: PopupMenuThemeData(
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 12,
            color: states.contains(WidgetState.disabled)
                ? c.mutedForeground.withValues(alpha: .45)
                : c.foreground,
          ),
        ),
      ),
      child: PopupMenuButton<T>(
        enabled: enabled,
        tooltip: tooltip,
        itemBuilder: itemBuilder,
        onSelected: onSelected,
        position: PopupMenuPosition.under,
        offset: const Offset(0, 8),
        color: c.card,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: Colors.black26,
        menuPadding: const EdgeInsets.all(6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: c.border),
        ),
        child: child,
      ),
    );
  }
}

/// Non-interactive trigger surface. ZoraPopover owns focus and the tap action.
class ZoraMenuTrigger extends StatefulWidget {
  const ZoraMenuTrigger({
    super.key,
    required this.label,
    required this.icon,
    this.enabled = true,
    this.maxWidth = double.infinity,
    this.chevron = false,
  });
  final String label;
  final IconData icon;
  final bool enabled, chevron;
  final double maxWidth;
  @override
  State<ZoraMenuTrigger> createState() => _ZoraMenuTriggerState();
}

class _ZoraMenuTriggerState extends State<ZoraMenuTrigger> {
  bool hovered = false;
  @override
  Widget build(BuildContext context) {
    final p = ZoraPalette.of(context);
    final c = p.colors;
    return MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.forbidden,
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      child: Opacity(
        opacity: widget.enabled ? 1 : ZoraPalette.disabledOpacity,
        child: AnimatedContainer(
          duration: ZoraPalette.duration,
          constraints: BoxConstraints(maxWidth: widget.maxWidth),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: hovered && widget.enabled ? p.container : p.low,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: c.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Icon(widget.icon, size: 14, color: c.mutedForeground),
              Flexible(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ZoraPalette.label.copyWith(
                    fontSize: 12,
                    color: c.foreground,
                  ),
                ),
              ),
              if (widget.chevron)
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 16,
                  color: c.mutedForeground,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
