import 'package:flutter/material.dart';

import 'palette.dart';

class ZoraBadge extends StatelessWidget {
  const ZoraBadge(
    this.label, {
    super.key,
    this.tone = ZoraTone.neutral,
    this.dot = false,
    this.leading,
    this.detail,
    this.onTap,
  });
  final String label;
  final ZoraTone tone;
  final bool dot;
  final Widget? leading;
  final String? detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = ZoraPalette.of(context);
    final status = p.tone(tone);
    final shape = StadiumBorder(
      side: tone == ZoraTone.neutral
          ? BorderSide(color: p.colors.border)
          : BorderSide.none,
    );
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          ?leading,
          if (dot)
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: status.ink,
              ),
              child: const SizedBox.square(dimension: 6),
            ),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ZoraPalette.label.copyWith(
                fontSize: 11.5,
                color: status.ink,
              ),
            ),
          ),
          if (detail?.isNotEmpty == true)
            Flexible(
              flex: 3,
              child: Text(
                detail!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: status.ink,
                  fontFamily: 'JetBrains Mono',
                  fontFamilyFallback: const ['SF Mono', 'Menlo', 'monospace'],
                ),
              ),
            ),
        ],
      ),
    );
    return Material(
      shape: shape,
      color: status.fill,
      child: onTap == null
          ? content
          : InkWell(customBorder: shape, onTap: onTap, child: content),
    );
  }
}

class ZoraAlert extends StatelessWidget {
  const ZoraAlert(
    this.message, {
    super.key,
    this.tone = ZoraTone.info,
    this.trailing,
    this.icon,
    this.title,
    this.tag,
  });
  final String message;
  final String? title, tag;
  final ZoraTone tone;
  final Widget? trailing;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = ZoraPalette.of(context);
    final status = p.tone(tone);
    final success = tone == ZoraTone.success;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: status.fill.withValues(alpha: success ? .55 : .6),
        border: Border.all(color: status.ink.withValues(alpha: .25)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        spacing: 8,
        children: [
          Icon(
            icon ??
                switch (tone) {
                  ZoraTone.success => Icons.check_circle_outline,
                  ZoraTone.danger ||
                  ZoraTone.warning => Icons.warning_amber_rounded,
                  _ => Icons.info_outline,
                },
            size: 16,
            color: status.ink,
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: [
                if (title != null)
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        title!,
                        style: TextStyle(
                          color: status.ink,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (tag?.isNotEmpty == true) ZoraBadge(tag!, tone: tone),
                    ],
                  ),
                Text(
                  message,
                  style: TextStyle(
                    color: success ? p.colors.foreground : status.ink,
                    fontSize: 12.5,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null)
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 120),
              child: trailing!,
            ),
        ],
      ),
    );
  }
}

class ZoraProgress extends StatelessWidget {
  const ZoraProgress({
    super.key,
    this.value,
    this.label,
    this.semanticsLabel,
    this.minHeight = 8,
    this.color,
    this.backgroundColor,
  });
  final double? value;
  final String? label, semanticsLabel;
  final double minHeight;
  final Color? color, backgroundColor;

  @override
  Widget build(BuildContext context) {
    final p = ZoraPalette.of(context);
    final bar = LinearProgressIndicator(
      value: value,
      minHeight: minHeight,
      color: color ?? p.colors.primary,
      backgroundColor: backgroundColor ?? p.container,
      borderRadius: BorderRadius.circular(999),
      semanticsLabel: semanticsLabel ?? label,
    );
    if (label == null) return bar;
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label!,
                style: TextStyle(
                  color: p.colors.mutedForeground,
                  fontSize: 11.5,
                ),
              ),
            ),
            if (value != null)
              Text(
                '${(value! * 100).round()}%',
                style: TextStyle(
                  fontFamily: 'JetBrains Mono',
                  fontSize: 11.5,
                  color: p.colors.foreground,
                ),
              ),
          ],
        ),
        bar,
      ],
    );
  }
}
