import 'dart:io';
import 'dart:ui' as ui;

import 'package:zora_flutter/l10n/l10n.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:pasteboard/pasteboard.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../ui/widgets/app_toast.dart';
import '../../../ui/widgets/zora_icon_button.dart';
import 'run_image_hover.dart';

String mediaSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final mb = bytes >= 1024 * 1024;
  final value = bytes / (mb ? 1024 * 1024 : 1024);
  return '${value.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')} ${mb ? 'MB' : 'KB'}';
}

/// Read the original dimensions without decoding a full-resolution bitmap.
Future<String?> imageDimensions(String path) async {
  try {
    final buffer = await ui.ImmutableBuffer.fromFilePath(path);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        return '${descriptor.width}×${descriptor.height}';
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
  } catch (_) {
    return null;
  }
}

@immutable
class RunImage {
  const RunImage({
    required this.path,
    required this.name,
    this.dimensions,
    this.size,
    this.model,
  });

  final String path;
  final String name;
  final String? dimensions;
  final String? size;
  final String? model;

  // pasteboard silently ignores image writes on unsupported platforms.
  static bool get canCopy =>
      Platform.isMacOS ||
      Platform.isWindows ||
      Platform.isIOS ||
      Platform.isAndroid;

  Future<void> copy(BuildContext context) async {
    try {
      final bytes = await File(path).readAsBytes();
      await Pasteboard.writeImage(bytes);
      if (context.mounted) {
        AppToast.success(context, context.l10n.runImageCopied);
      }
    } on FileSystemException {
      if (context.mounted) {
        AppToast.error(context, context.l10n.runOriginalMissing);
      }
    } catch (_) {
      if (context.mounted) {
        AppToast.error(context, context.l10n.runCopyImageFailed);
      }
    }
  }

  Future<void> save(BuildContext context) async {
    try {
      final bytes = await File(path).readAsBytes();
      if (!context.mounted) return;
      final saved = await FilePicker.saveFile(
        dialogTitle: context.l10n.runSaveOriginal,
        fileName: name,
        bytes: bytes,
      );
      if (saved != null && context.mounted) {
        AppToast.success(context, context.l10n.runImageSaved);
      }
    } on FileSystemException {
      if (context.mounted) {
        AppToast.error(context, context.l10n.runOriginalMissing);
      }
    } catch (_) {
      if (context.mounted) AppToast.error(context, context.l10n.runSaveFailed);
    }
  }

  void preview(
    BuildContext context, {
    String? resolution,
    ValueChanged<String>? onReveal,
  }) {
    final colors = ShadTheme.of(context).colorScheme;
    final caption = [
      name,
      ?(dimensions ?? resolution),
      ?size,
      if (model?.isNotEmpty == true) model!,
    ].join(' · ');
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.8),
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(18),
        backgroundColor: colors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: colors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 896),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Tooltip(
                        message: caption,
                        child: Text(
                          caption,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: colors.foreground,
                          ),
                        ),
                      ),
                    ),
                    if (canCopy)
                      ZoraIconButton(
                        icon: LucideIcons.copy,
                        tooltip: context.l10n.runCopyImage,
                        onPressed: () => copy(ctx),
                      ),
                    if (onReveal != null)
                      ZoraIconButton(
                        icon: Icons.folder_open_rounded,
                        tooltip: context.l10n.runOpenFolder,
                        onPressed: () => onReveal(path),
                      ),
                    ZoraIconButton(
                      icon: Icons.file_download_outlined,
                      tooltip: context.l10n.runSaveOriginal,
                      onPressed: () => save(ctx),
                    ),
                    ZoraIconButton(
                      icon: Icons.close_rounded,
                      tooltip: context.l10n.runClosePreview,
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: Container(
                  width: double.infinity,
                  height: MediaQuery.sizeOf(ctx).height * .7,
                  color: colors.muted,
                  padding: const EdgeInsets.all(16),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: _ZoomablePreview(
                      child: Image.file(
                        File(path),
                        fit: BoxFit.contain,
                        semanticLabel: name,
                        errorBuilder: (_, _, _) => const _MissingImage(),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ZoomablePreview extends StatefulWidget {
  const _ZoomablePreview({required this.child});

  final Widget child;

  @override
  State<_ZoomablePreview> createState() => _ZoomablePreviewState();
}

class _ZoomablePreviewState extends State<_ZoomablePreview> {
  final _controller = TransformationController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Matrix4>(
    valueListenable: _controller,
    child: InteractiveViewer(
      transformationController: _controller,
      maxScale: 8,
      child: widget.child,
    ),
    builder: (context, matrix, viewer) {
      final zoomed = matrix.getMaxScaleOnAxis() > 1.001;
      return MouseRegion(
        cursor: zoomed ? SystemMouseCursors.zoomOut : SystemMouseCursors.zoomIn,
        child: GestureDetector(
          onTapUp: (details) {
            final point = details.localPosition;
            // Keep the selected point stationary when toggling magnification.
            _controller.value = zoomed
                ? Matrix4.identity()
                : (Matrix4.identity()
                    ..translateByDouble(-point.dx * .5, -point.dy * .5, 0, 1)
                    ..scaleByDouble(1.5, 1.5, 1, 1));
          },
          child: viewer,
        ),
      );
    },
  );
}

class _MissingImage extends StatelessWidget {
  const _MissingImage();

  @override
  Widget build(BuildContext context) => Center(
    child: Text(
      context.l10n.runImageMissing,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 11,
        color: ShadTheme.of(context).colorScheme.mutedForeground,
      ),
    ),
  );
}

/// Wrap avoids a second scrollable inside the conversation ListView.
class RunImageGrid extends StatelessWidget {
  const RunImageGrid({super.key, required this.images, this.onReveal});

  final List<RunImage> images;
  final ValueChanged<String>? onReveal;

  @override
  Widget build(BuildContext context) => RunImageGridLayout(
    count: images.length,
    itemBuilder: (_, index) =>
        RunImageTile(image: images[index], onReveal: onReveal),
  );
}

class RunImageGridLayout extends StatelessWidget {
  const RunImageGridLayout({
    super.key,
    required this.count,
    required this.itemBuilder,
    this.aspectRatio,
  });

  final int count;
  final IndexedWidgetBuilder itemBuilder;
  final double? aspectRatio;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final single = count == 1;
      final columns = single || constraints.maxWidth < 240 ? 1 : 2;
      final width = (constraints.maxWidth - (columns - 1) * 8) / columns;
      final ratio = aspectRatio;
      final height = single ? (width * .56).clamp(120.0, 208.0) : 128.0;
      final tileSize = ratio == null
          ? Size(single ? width.clamp(0.0, 360.0) : width, height)
          : applyBoxFit(
              BoxFit.contain,
              Size(ratio, 1),
              Size(width, height),
            ).destination;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var i = 0; i < count; i++)
            SizedBox.fromSize(size: tileSize, child: itemBuilder(context, i)),
        ],
      );
    },
  );
}

class RunImageTile extends StatefulWidget {
  const RunImageTile({
    super.key,
    required this.image,
    this.featured = false,
    this.fallbackAspectRatio = 1,
    this.onReveal,
  });

  final RunImage image;
  final bool featured;
  final double fallbackAspectRatio;
  final ValueChanged<String>? onReveal;

  @override
  State<RunImageTile> createState() => _RunImageTileState();
}

class _RunImageTileState extends State<RunImageTile> {
  late Future<String?> _resolution;

  @override
  void initState() {
    super.initState();
    _readResolution();
  }

  @override
  void didUpdateWidget(RunImageTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.image.path != oldWidget.image.path ||
        widget.image.dimensions != oldWidget.image.dimensions) {
      _readResolution();
    }
  }

  void _readResolution() {
    final image = widget.image;
    _resolution = image.dimensions != null
        ? Future.value(image.dimensions)
        : imageDimensions(image.path);
  }

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final image = widget.image;
    final badge = Colors.black.withValues(alpha: .75);
    return FutureBuilder<String?>(
      key: ValueKey((image.path, image.dimensions)),
      future: _resolution,
      initialData: image.dimensions,
      builder: (context, snapshot) {
        final resolution = snapshot.data;
        final pixels = LayoutBuilder(
          builder: (context, box) => Image.file(
            File(image.path),
            cacheWidth: (box.maxWidth * MediaQuery.devicePixelRatioOf(context))
                .round()
                .clamp(1, 1600),
            fit: BoxFit.contain,
            semanticLabel: image.name,
            errorBuilder: (_, _, _) => const _MissingImage(),
          ),
        );
        void preview() => image.preview(
          context,
          resolution: resolution,
          onReveal: widget.onReveal,
        );
        if (widget.featured) {
          final parts = resolution?.split('×');
          final width = double.tryParse(parts?.first ?? '') ?? 0;
          final height = double.tryParse(parts?.last ?? '') ?? 0;
          final reveal = widget.onReveal;
          return Align(
            widthFactor: 1,
            heightFactor: 1,
            alignment: Alignment.centerLeft,
            child: AspectRatio(
              aspectRatio: width > 0 && height > 0
                  ? width / height
                  : widget.fallbackAspectRatio,
              child: RunImageHover(
                name: image.name,
                metadata: [?resolution, ?image.size].join(' · '),
                onPreview: preview,
                onSave: () => image.save(context),
                onCopy: RunImage.canCopy ? () => image.copy(context) : null,
                onReveal: reveal == null ? null : () => reveal(image.path),
                child: pixels,
              ),
            ),
          );
        }
        final label = resolution ?? image.size;
        return Material(
          color: colors.card,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            side: BorderSide(color: colors.border),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              pixels,
              if (label != null)
                Positioned(
                  bottom: 6,
                  left: 6,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: badge,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      child: Text(
                        label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontFamily: 'Menlo',
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                top: 6,
                right: 6,
                child: CircleAvatar(
                  radius: 12,
                  backgroundColor: badge,
                  child: const Icon(
                    Icons.open_in_full_rounded,
                    size: 14,
                    color: Colors.white,
                  ),
                ),
              ),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  mouseCursor: SystemMouseCursors.click,
                  onTap: preview,
                  child: Semantics(
                    button: true,
                    label: context.l10n.runZoomImage(image.name),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
