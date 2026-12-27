import 'dart:ui' as ui;

import 'package:zora_flutter/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../ui/widgets/zora_icon_button.dart';

/// The action layer is confined to the visible image, including in a grid.
class RunImageHover extends StatefulWidget {
  const RunImageHover({
    super.key,
    required this.child,
    required this.name,
    required this.metadata,
    required this.onPreview,
    required this.onSave,
    this.onCopy,
    this.onReveal,
  });

  final Widget child;
  final String name;
  final String metadata;
  final VoidCallback onPreview;
  final VoidCallback onSave;
  final VoidCallback? onCopy;
  final VoidCallback? onReveal;

  @override
  State<RunImageHover> createState() => _RunImageHoverState();
}

class _RunImageHoverState extends State<RunImageHover> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    final border = ShadTheme.of(context).colorScheme.border;
    return MouseRegion(
      cursor: SystemMouseCursors.zoomIn,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: border.withValues(alpha: .6)),
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            fit: StackFit.expand,
            children: [
              AnimatedScale(
                scale: _hovered ? 1.015 : 1,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOut,
                child: widget.child,
              ),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  mouseCursor: SystemMouseCursors.zoomIn,
                  hoverColor: Colors.transparent,
                  onTap: widget.onPreview,
                  child: Semantics(
                    button: true,
                    label: context.l10n.runZoomImage(widget.name),
                  ),
                ),
              ),
              IgnorePointer(
                ignoring: !_hovered,
                child: TweenAnimationBuilder<double>(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  tween: Tween(end: _hovered ? 1 : 0),
                  builder: (context, value, child) => value == 0
                      ? const SizedBox.shrink()
                      : Opacity(
                          opacity: value,
                          child: _overlay(4 * (1 - value)),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _button(IconData icon, String tooltip, VoidCallback action) =>
      ClipOval(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 4, sigmaY: 4),
          child: ZoraIconButton(
            icon: icon,
            onImage: true,
            tooltip: tooltip,
            onPressed: action,
          ),
        ),
      );

  Widget _overlay(double offset) {
    final actions = [
      _button(LucideIcons.zoomIn, context.l10n.runZoom, widget.onPreview),
      _button(
        LucideIcons.download,
        context.l10n.runSaveOriginal,
        widget.onSave,
      ),
      if (widget.onCopy case final copy?)
        _button(LucideIcons.copy, context.l10n.runCopyImage, copy),
      if (widget.onReveal case final reveal?)
        _button(LucideIcons.folderOpen, context.l10n.runRevealFolder, reveal),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final narrow = box.maxWidth < 166;
        final inset = narrow ? 6.0 : 10.0;
        final wrap = narrow && box.maxHeight >= 88;
        return Stack(
          fit: StackFit.expand,
          children: [
            const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x4D000000),
                      Colors.transparent,
                      Color(0x73000000),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(inset),
              child: Align(
                alignment: Alignment.topRight,
                child: Transform.translate(
                  offset: Offset(0, offset),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: wrap ? 70 : null,
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 6,
                        runSpacing: 6,
                        children: actions,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (widget.metadata.isNotEmpty &&
                box.maxHeight >= (wrap ? 110 : 80))
              Positioned(
                left: inset,
                right: inset,
                bottom: inset,
                child: IgnorePointer(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: DecoratedBox(
                        decoration: const ShapeDecoration(
                          shape: StadiumBorder(),
                          color: Color(0x99000000),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 2,
                          ),
                          child: Text(
                            widget.metadata,
                            style: const TextStyle(
                              fontFamily: 'Menlo',
                              fontSize: 10.5,
                              color: Color(0xF2FFFFFF),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
