import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

import 'palette.dart';

class ZoraSelect<T extends Object> extends StatefulWidget {
  const ZoraSelect({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    required this.label,
    this.placeholder,
    this.error,
    this.inputKey,
    this.tag,
    this.recommended,
    this.small = false,
  });

  final List<T> options;
  final T? value;
  final bool small;
  final ValueChanged<T?>? onChanged;
  final String Function(T) label;
  final String? placeholder, error;
  final Key? inputKey;
  final String? Function(T)? tag;
  final bool Function(T)? recommended;

  @override
  State<ZoraSelect<T>> createState() => _ZoraSelectState<T>();
}

class _ZoraSelectState<T extends Object> extends State<ZoraSelect<T>> {
  final _focus = FocusNode();
  bool get _enabled => widget.onChanged != null && widget.options.isNotEmpty;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Widget _label(ZoraPalette p, T option, {bool trigger = false}) {
    final c = p.colors;
    final tag = widget.tag?.call(option);
    final recommended = widget.recommended?.call(option) ?? false;
    final selected = widget.value == option;
    final chip = trigger || recommended;
    return Row(
      children: [
        Flexible(
          flex: 2,
          child: Text(
            widget.label(option),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ZoraPalette.label.copyWith(
              fontSize: widget.small
                  ? 12
                  : trigger
                  ? 13
                  : 12.5,
              fontWeight: selected && !trigger
                  ? FontWeight.w500
                  : FontWeight.w400,
              color: c.foreground,
            ),
          ),
        ),
        if (tag != null && tag.isNotEmpty) ...[
          const SizedBox(width: 8),
          Flexible(
            child: Container(
              padding: chip
                  ? const EdgeInsets.symmetric(horizontal: 6, vertical: 2)
                  : EdgeInsets.zero,
              decoration: chip
                  ? BoxDecoration(
                      color: recommended ? p.selectedFill : p.container,
                      borderRadius: BorderRadius.circular(999),
                    )
                  : null,
              child: Text(
                tag,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: chip ? 10 : 11,
                  fontWeight: recommended ? FontWeight.w500 : FontWeight.w400,
                  color: recommended ? c.primary : c.mutedForeground,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _option(ZoraPalette p, T option, double width) {
    final selected = option == widget.value;
    final c = p.colors;
    return SizedBox(
      width: width,
      child: Semantics(
        selected: selected,
        child: MenuItemButton(
          onPressed: _enabled ? () => widget.onChanged?.call(option) : null,
          style: ButtonStyle(
            visualDensity: VisualDensity.standard,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            minimumSize: WidgetStatePropertyAll(
              Size(0, widget.small ? 30 : 36),
            ),
            padding: WidgetStatePropertyAll(
              EdgeInsets.symmetric(
                horizontal: 10,
                vertical: widget.small ? 5 : 8,
              ),
            ),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            backgroundColor: WidgetStatePropertyAll(
              selected
                  ? p.selectedFill.withValues(alpha: .55)
                  : Colors.transparent,
            ),
            overlayColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.focused)
                  ? c.primary.withValues(alpha: .12)
                  : s.contains(WidgetState.hovered) && !selected
                  ? p.low
                  : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              Expanded(child: _label(p, option)),
              if (selected) ...[
                const SizedBox(width: 8),
                Icon(LucideIcons.check, size: 14, color: c.primary),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = ZoraPalette.of(context);
    final c = p.colors;
    final value = widget.value;
    final danger = p.tone(ZoraTone.danger).ink;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : 240.0;
        return SizedBox(
          width: width,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MenuAnchor(
                key: ValueKey((widget.inputKey, _enabled)),
                childFocusNode: _focus,
                alignmentOffset: const Offset(0, 6),
                style: MenuStyle(
                  alignment: AlignmentDirectional.bottomStart,
                  minimumSize: WidgetStatePropertyAll(Size(width, 0)),
                  maximumSize: WidgetStatePropertyAll(Size(width, 280)),
                  padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
                  backgroundColor: WidgetStatePropertyAll(c.card),
                  surfaceTintColor: const WidgetStatePropertyAll(
                    Colors.transparent,
                  ),
                  elevation: const WidgetStatePropertyAll(10),
                  shadowColor: WidgetStatePropertyAll(
                    Colors.black.withValues(alpha: .22),
                  ),
                  shape: WidgetStatePropertyAll(
                    RoundedRectangleBorder(
                      side: BorderSide(color: c.border),
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
                menuChildren: [
                  for (var i = 0; i < widget.options.length; i++) ...[
                    if (i > 0) const SizedBox(height: 2),
                    _option(p, widget.options[i], (width - 12).clamp(0, width)),
                  ],
                ],
                builder: (context, menu, child) {
                  final open = menu.isOpen;
                  return Semantics(
                    expanded: open,
                    child: Opacity(
                      opacity: _enabled ? 1 : ZoraPalette.disabledOpacity,
                      child: TextButton(
                        key: widget.inputKey,
                        focusNode: _focus,
                        onPressed: !_enabled
                            ? null
                            : () => open ? menu.close() : menu.open(),
                        style: ButtonStyle(
                          visualDensity: VisualDensity.standard,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          minimumSize: WidgetStatePropertyAll(
                            Size(0, widget.small ? 30 : 38),
                          ),
                          padding: WidgetStatePropertyAll(
                            EdgeInsets.symmetric(
                              horizontal: widget.small ? 9 : 12,
                              vertical: widget.small ? 4 : 8,
                            ),
                          ),
                          shape: WidgetStatePropertyAll(
                            RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          side: WidgetStateProperty.resolveWith(
                            (s) => BorderSide(
                              color: widget.error != null
                                  ? danger
                                  : open || s.contains(WidgetState.focused)
                                  ? c.primary
                                  : c.border,
                            ),
                          ),
                          backgroundColor: WidgetStatePropertyAll(p.low),
                          overlayColor: WidgetStatePropertyAll(
                            p.container.withValues(alpha: .6),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: value == null
                                  ? Text(
                                      widget.placeholder ?? '',
                                      overflow: TextOverflow.ellipsis,
                                      style: ZoraPalette.label.copyWith(
                                        color: c.mutedForeground,
                                      ),
                                    )
                                  : _label(p, value, trigger: true),
                            ),
                            const SizedBox(width: 8),
                            AnimatedRotation(
                              turns: open ? .5 : 0,
                              duration: const Duration(milliseconds: 200),
                              child: Icon(
                                LucideIcons.chevronDown,
                                size: widget.small ? 14 : 16,
                                color: c.mutedForeground,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
              if (widget.error case final error?)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    error,
                    style: TextStyle(color: danger, fontSize: 11),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
