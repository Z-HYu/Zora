import 'package:zora_flutter/l10n/l10n.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class MediaDropZone extends StatefulWidget {
  const MediaDropZone({
    super.key,
    required this.enabled,
    required this.onPick,
    required this.onDrop,
  });

  final bool enabled;
  final VoidCallback onPick;
  final ValueChanged<List<String>> onDrop;

  @override
  State<MediaDropZone> createState() => _MediaDropZoneState();
}

class _MediaDropZoneState extends State<MediaDropZone> {
  bool _dragging = false;
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final active = widget.enabled && (_dragging || _hover);
    return DropTarget(
      enable: widget.enabled && ModalRoute.isCurrentOf(context) != false,
      onDragEntered: (_) => setState(() => _dragging = true),
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: (details) {
        setState(() => _dragging = false);
        widget.onDrop([
          for (final f in details.files.whereType<DropItemFile>()) f.path,
        ]);
      },
      child: CustomPaint(
        foregroundPainter: _DropBorder(
          colors.primary.withValues(alpha: active ? .8 : .4),
        ),
        child: Material(
          color: active
              ? Color.lerp(colors.card, colors.primary, .11)
              : Color.lerp(colors.card, colors.muted, .55),
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onHover: (hover) => setState(() => _hover = hover),
            onTap: widget.enabled ? widget.onPick : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 20),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: Color.lerp(
                      colors.card,
                      colors.primary,
                      .22,
                    ),
                    child: Icon(
                      Icons.file_upload_outlined,
                      size: 18,
                      color: colors.foreground,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    !widget.enabled
                        ? context.l10n.runReturnToAttach
                        : _dragging
                        ? context.l10n.runDropFiles
                        : context.l10n.runPickOrDrop,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: colors.foreground,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    context.l10n.runSupportedFormats,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: colors.mutedForeground,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DropBorder extends CustomPainter {
  const _DropBorder(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1),
          const Radius.circular(15),
        ),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final metric in outline.computeMetrics()) {
      for (double offset = 0; offset < metric.length; offset += 9) {
        canvas.drawPath(metric.extractPath(offset, offset + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DropBorder oldDelegate) => oldDelegate.color != color;
}
