import 'package:flutter/material.dart';

import 'palette.dart';

enum ZoraButtonVariant { primary, secondary, outline, ghost, danger }

class ZoraButton extends StatelessWidget {
  const ZoraButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.variant = ZoraButtonVariant.primary,
    this.small = false,
    this.loading = false,
    this.icon,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final Widget? icon;
  final ZoraButtonVariant variant;
  final bool small;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final p = ZoraPalette.of(context);
    final c = p.colors;
    final danger = p.tone(ZoraTone.danger);

    final outline = variant == ZoraButtonVariant.outline;
    final ghost = variant == ZoraButtonVariant.ghost;
    final (fill, ink, hover) = switch (variant) {
      ZoraButtonVariant.primary => (c.primary, c.primaryForeground, p.hover),
      ZoraButtonVariant.secondary => (
        p.selectedFill,
        c.accentForeground,
        Color.lerp(p.selectedFill, Colors.black, .05)!,
      ),
      ZoraButtonVariant.outline => (c.card, c.foreground, p.low),
      ZoraButtonVariant.ghost => (
        p.container.withValues(alpha: 0),
        c.mutedForeground,
        p.container,
      ),
      ZoraButtonVariant.danger => (
        danger.fill,
        danger.ink,
        Color.lerp(danger.fill, Colors.black, .05)!,
      ),
    };

    final action = loading ? null : onPressed;
    final style = ButtonStyle(
      animationDuration: ZoraPalette.duration,
      foregroundBuilder: (context, states, child) => AnimatedScale(
        scale: !ghost && !outline && states.contains(WidgetState.pressed)
            ? .98
            : 1,
        duration: ZoraPalette.duration,
        child: child,
      ),
      shape: const WidgetStatePropertyAll(StadiumBorder()),
      elevation: const WidgetStatePropertyAll(0),
      visualDensity: VisualDensity.standard,
      minimumSize: WidgetStatePropertyAll(Size(0, small ? 28 : 32)),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: WidgetStatePropertyAll(
        EdgeInsets.symmetric(
          horizontal: small
              ? 12
              : ghost
              ? 14
              : 16,
          vertical: small ? 4 : 6,
        ),
      ),
      textStyle: WidgetStatePropertyAll(
        ZoraPalette.label.copyWith(fontSize: small ? 12 : 13),
      ),
      foregroundColor: WidgetStateProperty.resolveWith(
        (s) => loading
            ? c.mutedForeground
            : ghost && s.contains(WidgetState.hovered)
            ? c.foreground
            : ink,
      ),
      backgroundColor: WidgetStateProperty.resolveWith(
        (s) => loading
            ? p.low
            : s.contains(WidgetState.hovered)
            ? hover
            : fill,
      ),
      overlayColor: WidgetStateProperty.resolveWith(
        (s) => ink.withValues(
          alpha:
              s.contains(WidgetState.focused) || s.contains(WidgetState.pressed)
              ? .14
              : 0,
        ),
      ),
      side: WidgetStatePropertyAll(
        outline || loading ? BorderSide(color: c.border) : BorderSide.none,
      ),
      mouseCursor: WidgetStatePropertyAll(
        loading
            ? SystemMouseCursors.wait
            : action == null
            ? SystemMouseCursors.forbidden
            : SystemMouseCursors.click,
      ),
    );
    final leading = loading
        ? SizedBox.square(
            dimension: 14,
            child: CircularProgressIndicator(
              strokeWidth: 1.6,
              color: c.mutedForeground,
            ),
          )
        : icon;
    final content = leading == null
        ? child
        : Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              leading,
              Flexible(child: child),
            ],
          );
    final button = outline
        ? OutlinedButton(style: style, onPressed: action, child: content)
        : ghost
        ? TextButton(style: style, onPressed: action, child: content)
        : FilledButton(style: style, onPressed: action, child: content);
    return Opacity(
      opacity: action == null && !loading ? ZoraPalette.disabledOpacity : 1,
      child: button,
    );
  }
}
