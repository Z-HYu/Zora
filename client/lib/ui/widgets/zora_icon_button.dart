/// 全项目统一的圆形图标按钮组件。
///
/// 设计约定：
/// - 全圆角（`BorderRadius.circular(999)`）且桌面端统一 `SystemMouseCursors.click`。
/// - Hover / Pressed / Active 状态插值全部基于同一底色 `base.withValues(alpha: ...)`，
///   严禁与 `Colors.transparent` 插值，避免关闭弹窗/切态时背景闪现黑色。
/// - `MouseRegion` 位于最外层，保证 `Tooltip` 不会遮挡鼠标手型和悬停检测。
library;

import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../components/icons/zora_icon.dart';

class ZoraIconButton extends StatefulWidget {
  /// Supply either [icon] for a font icon or [glyph] for a Zora vector.
  final IconData? icon;
  final ZoraIcons? glyph;
  final IconData? activeIcon;
  final String? tooltip;
  final VoidCallback? onPressed;
  final bool isActive;
  final bool outlined;
  final bool onImage;
  final double size;
  final double iconSize;
  final Color? color;
  final Color? activeColor;
  final Color? hoverColor;

  const ZoraIconButton({
    super.key,
    this.icon,
    this.glyph,
    this.activeIcon,
    this.tooltip,
    this.onPressed,
    this.isActive = false,
    this.outlined = false,
    this.onImage = false,
    this.size = 32,
    this.iconSize = 16,
    this.color,
    this.activeColor,
    this.hoverColor,
  }) : assert((icon == null) != (glyph == null)),
       assert(glyph == null || activeIcon == null);

  const ZoraIconButton.retry({
    Key? key,
    required VoidCallback? onPressed,
    required String tooltip,
  }) : this(
         key: key,
         icon: LucideIcons.refreshCcw,
         tooltip: tooltip,
         size: 28,
         iconSize: 14,
         onPressed: onPressed,
       );

  @override
  State<ZoraIconButton> createState() => _ZoraIconButtonState();
}

class _ZoraIconButtonState extends State<ZoraIconButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final enabled = widget.onPressed != null;
    final base =
        widget.hoverColor ??
        (widget.outlined
            ? theme.colorScheme.secondary
            : theme.colorScheme.accent);

    final Color bg;
    if (!enabled) {
      bg = widget.outlined ? theme.colorScheme.card : base.withValues(alpha: 0);
    } else if (widget.onImage) {
      bg = Colors.black.withValues(
        alpha: _pressed
            ? .92
            : _hovered || _focused
            ? .85
            : .65,
      );
    } else if (_pressed) {
      bg = base.withValues(alpha: 0.92);
    } else if (widget.isActive) {
      bg = _hovered ? base : base.withValues(alpha: 0.88);
    } else if (_hovered || _focused) {
      bg = base.withValues(alpha: 0.65);
    } else {
      bg = widget.outlined ? theme.colorScheme.card : base.withValues(alpha: 0);
    }

    final Color fg;
    if (!enabled) {
      fg = (widget.color ?? theme.colorScheme.mutedForeground).withValues(
        alpha: 0.45,
      );
    } else if (widget.onImage) {
      fg = Colors.white;
    } else if (widget.isActive) {
      fg = widget.activeColor ?? theme.colorScheme.primary;
    } else if (_hovered || _focused) {
      fg = theme.colorScheme.foreground;
    } else {
      fg = widget.color ?? theme.colorScheme.mutedForeground;
    }

    final glyph = widget.glyph;
    final core = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onPressed,
      onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
      onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
      onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        width: widget.size,
        height: widget.size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          border: widget.outlined
              ? Border.all(color: theme.colorScheme.border)
              : null,
          borderRadius: BorderRadius.circular(999),
        ),
        child: glyph != null
            ? ZoraIcon(glyph, size: widget.iconSize, color: fg)
            : Icon(
                widget.isActive
                    ? (widget.activeIcon ?? widget.icon)
                    : widget.icon,
                size: widget.iconSize,
                color: fg,
              ),
      ),
    );

    final withTooltip = widget.tooltip != null && widget.tooltip!.isNotEmpty
        ? Tooltip(message: widget.tooltip!, child: core)
        : core;

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: enabled ? (_) => setState(() => _hovered = true) : null,
      onExit: enabled
          ? (_) => setState(() {
              _hovered = false;
              _pressed = false;
            })
          : null,
      child: FocusableActionDetector(
        enabled: enabled,
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onPressed?.call();
              return null;
            },
          ),
        },
        child: Semantics(button: true, enabled: enabled, child: withTooltip),
      ),
    );
  }
}
