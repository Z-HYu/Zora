import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../ui/widgets/app_toast.dart';
import '../../../ui/widgets/zora_icon_button.dart';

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
  });

  final String path;
  final String name;
  final String? dimensions;
  final String? size;

  Future<void> save(BuildContext context) async {
    try {
      final bytes = await File(path).readAsBytes();
      if (!context.mounted) return;
      final saved = await FilePicker.saveFile(
        dialogTitle: '保存原图',
        fileName: name,
        bytes: bytes,
      );
      if (saved != null && context.mounted) AppToast.success(context, '图片已保存');
    } on FileSystemException {
      if (context.mounted) AppToast.error(context, '无法读取原图，请检查文件是否已移动');
    } catch (_) {
      if (context.mounted) AppToast.error(context, '保存失败，请检查目标目录的权限');
    }
  }

  void preview(
    BuildContext context, {
    String? resolution,
    ValueChanged<String>? onReveal,
  }) {
    final colors = ShadTheme.of(context).colorScheme;
    final caption = [name, ?(dimensions ?? resolution), ?size].join(' · ');
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.75),
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(18),
        backgroundColor: colors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: colors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 768),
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
                    if (onReveal != null)
                      ZoraIconButton(
                        icon: Icons.folder_open_rounded,
                        tooltip: '打开目录',
                        onPressed: () => onReveal(path),
                      ),
                    ZoraIconButton(
                      icon: Icons.file_download_outlined,
                      tooltip: '保存原图',
                      onPressed: () => save(ctx),
                    ),
                    ZoraIconButton(
                      icon: Icons.close_rounded,
                      tooltip: '关闭预览',
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: Container(
                  width: double.infinity,
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(ctx).height * .7,
                  ),
                  color: colors.muted,
                  padding: const EdgeInsets.all(16),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: InteractiveViewer(
                      maxScale: 8,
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

class _MissingImage extends StatelessWidget {
  const _MissingImage();

  @override
  Widget build(BuildContext context) => Center(
    child: Text(
      '图片文件不存在或已移动',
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
  });

  final int count;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final single = count == 1;
      final columns = single || constraints.maxWidth < 240 ? 1 : 2;
      final width = (constraints.maxWidth - (columns - 1) * 8) / columns;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var i = 0; i < count; i++)
            SizedBox(
              width: single ? width.clamp(0, 360) : width,
              height: single ? (width * .56).clamp(120, 208) : 128,
              child: itemBuilder(context, i),
            ),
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
    this.onReveal,
  });

  final RunImage image;
  final bool featured;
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
      key: ValueKey(image.path),
      future: _resolution,
      initialData: image.dimensions,
      builder: (context, snapshot) {
        final label = snapshot.data ?? image.size;
        return Material(
          color: colors.card,
          clipBehavior: Clip.antiAlias,
          shape: widget.featured
              ? null
              : RoundedRectangleBorder(
                  side: BorderSide(color: colors.border),
                  borderRadius: BorderRadius.circular(12),
                ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              LayoutBuilder(
                builder: (context, box) => Image.file(
                  File(image.path),
                  cacheWidth:
                      (box.maxWidth * MediaQuery.devicePixelRatioOf(context))
                          .round()
                          .clamp(1, 1600),
                  fit: BoxFit.contain,
                  semanticLabel: image.name,
                  errorBuilder: (_, _, _) => const _MissingImage(),
                ),
              ),
              if (!widget.featured) ...[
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
              ],
              Material(
                color: Colors.transparent,
                child: InkWell(
                  mouseCursor: SystemMouseCursors.click,
                  onTap: () => image.preview(
                    context,
                    resolution: snapshot.data,
                    onReveal: widget.onReveal,
                  ),
                  child: Semantics(button: true, label: '放大 ${image.name}'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
