import 'dart:io';

import 'package:zora_flutter/l10n/l10n.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:zora_flutter/ui/components/components.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'run_image_view.dart';

enum AttachmentStatus { reading, ready, failed }

/// The runtime consumes local paths. Only local preparation is observable here.
class ComposerAttachment {
  ComposerAttachment(this.file);
  final PlatformFile file;
  AttachmentStatus status = AttachmentStatus.reading;
  String? dimensions;

  String get mime => switch (file.extension?.toLowerCase()) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'webp' => 'image/webp',
    'gif' => 'image/gif',
    _ => 'application/octet-stream',
  };

  bool get isImage => mime.startsWith('image/');

  Future<void> prepare() async {
    status = AttachmentStatus.reading;
    final path = file.path;
    if (path == null || path.isEmpty) {
      status = AttachmentStatus.failed;
      return;
    }
    if (isImage) {
      dimensions = await imageDimensions(path);
      status = dimensions == null
          ? AttachmentStatus.failed
          : AttachmentStatus.ready;
    } else {
      status = await File(path).exists()
          ? AttachmentStatus.ready
          : AttachmentStatus.failed;
    }
  }

  Map<String, dynamic> toInput() => {
    'type': isImage ? 'image' : 'file',
    'uri': file.path,
    'mime': mime,
    'name': file.name,
    'path': file.path,
    'size': file.size,
  };
}

class ComposerAttachments extends StatelessWidget {
  const ComposerAttachments({
    super.key,
    required this.items,
    required this.onRemove,
    required this.onRetry,
  });

  final List<ComposerAttachment> items;
  final ValueChanged<ComposerAttachment> onRemove;
  final ValueChanged<ComposerAttachment> onRetry;

  @override
  Widget build(BuildContext context) {
    // Keep the toolbar reachable when many files are selected.
    final height =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom;
    return SizedBox(
      width: double.infinity,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: height < 520 ? 64 : 138),
        child: SingleChildScrollView(
          primary: false,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final item in items)
                _AttachmentTile(
                  key: ObjectKey(item),
                  item: item,
                  onRemove: () => onRemove(item),
                  onRetry: () => onRetry(item),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AttachmentTile extends StatelessWidget {
  const _AttachmentTile({
    super.key,
    required this.item,
    required this.onRemove,
    required this.onRetry,
  });

  final ComposerAttachment item;
  final VoidCallback onRemove;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final dark = ShadTheme.of(context).brightness == Brightness.dark;
    final errorBackground = dark
        ? const Color(0xff601410)
        : const Color(0xfff9dedc);
    final errorForeground = dark
        ? const Color(0xffffdad6)
        : const Color(0xff8c1d18);
    final failed = item.status == AttachmentStatus.failed;
    final loading = item.status == AttachmentStatus.reading;
    final file = item.file;
    final label = mediaSize(file.size);

    return Tooltip(
      message: failed
          ? context.l10n.runReadRetry(file.name)
          : '${file.name} · $label',
      child: Material(
        color: failed ? errorBackground : colors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: failed
                ? errorForeground.withValues(alpha: .3)
                : loading && item.isImage
                ? colors.primary.withValues(alpha: .5)
                : colors.border,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: !item.isImage && !failed
            ? Container(
                height: 64,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: colors.accent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        LucideIcons.fileText,
                        size: 16,
                        color: colors.foreground,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 120),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              file.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                color: colors.foreground,
                              ),
                            ),
                            Text(
                              '$label · ${loading ? context.l10n.runReading : context.l10n.runReady}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontFamily: 'SF Mono',
                                fontFamilyFallback: const [
                                  'Menlo',
                                  'monospace',
                                ],
                                color: colors.mutedForeground,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    ZoraIconButton(
                      icon: LucideIcons.x,
                      iconSize: 12,
                      size: 20,
                      onPressed: onRemove,
                      tooltip: context.l10n.runRemoveAttachment,
                    ),
                  ],
                ),
              )
            : SizedBox.square(
                dimension: 64,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (!failed && file.path != null)
                      Image.file(
                        File(file.path!),
                        fit: BoxFit.cover,
                        cacheWidth: 160,
                        semanticLabel: file.name,
                        errorBuilder: (_, _, _) =>
                            const Icon(Icons.broken_image_outlined),
                      ),
                    if (loading)
                      // Only local preparation is observable, never invent a percentage.
                      ColoredBox(
                        color: Colors.black.withValues(alpha: .7),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                context.l10n.runReading,
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              ZoraProgress(
                                color: Colors.white,
                                backgroundColor: Colors.white30,
                                minHeight: 4,

                                semanticsLabel: context.l10n.runReadingImage,
                              ),
                            ],
                          ),
                        ),
                      )
                    else if (failed)
                      InkWell(
                        onTap: onRetry,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              LucideIcons.refreshCcw,
                              color: errorForeground,
                              size: 16,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              context.l10n.runRetryUpload,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w500,
                                color: errorForeground,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          mouseCursor: SystemMouseCursors.click,
                          onTap: () => RunImage(
                            path: file.path!,
                            name: file.name,
                            size: label,
                            dimensions: item.dimensions,
                          ).preview(context),
                          child: Semantics(
                            button: true,
                            label: context.l10n.runPreview(file.name),
                          ),
                        ),
                      ),
                    Positioned(
                      top: 0,
                      right: 0,
                      child: Tooltip(
                        message: loading
                            ? context.l10n.runCancelUpload
                            : context.l10n.runRemove,
                        child: InkWell(
                          onTap: onRemove,
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: CircleAvatar(
                              radius: 8,
                              backgroundColor: failed
                                  ? errorForeground
                                  : Colors.black.withValues(alpha: .75),
                              child: Icon(
                                LucideIcons.x,
                                size: 10,
                                color: failed && dark
                                    ? errorBackground
                                    : Colors.white,
                              ),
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
