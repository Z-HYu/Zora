import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../ui/widgets/zora_icon_button.dart';
import 'run_image_view.dart';
import 'timeline_builder.dart';

class ImageGenerationProgress extends StatelessWidget {
  const ImageGenerationProgress({super.key, required this.step});

  final ProcessStep step;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final progress = step.progress;
    final message = step.progressMessage?.trim();
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Color.lerp(colors.card, colors.muted, .55),
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                Icons.auto_awesome_outlined,
                color: colors.primary,
                size: 17,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message != null && message.isNotEmpty
                      ? message
                      : step.status == ProcessStepStatus.pending
                      ? '等待生成图片'
                      : '正在生成图片…',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.foreground,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              if (progress != null)
                Text(
                  '${(progress * 100).round()}%',
                  style: TextStyle(fontSize: 11, color: colors.primary),
                ),
            ],
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: progress,
            color: colors.primary,
            backgroundColor: colors.border,
            minHeight: 4,
            borderRadius: BorderRadius.circular(8),
          ),
        ],
      ),
    );
  }
}

/// Generated files stay visible when the execution details are collapsed.
class RunImageResult extends StatelessWidget {
  const RunImageResult({super.key, required this.step, this.onReveal});

  final ProcessStep step;
  final ValueChanged<String>? onReveal;

  static RunImage _toImage(ToolImageItem item) {
    final w = item.width;
    final h = item.height;
    return RunImage(
      path: item.path,
      name: item.path.split(RegExp(r'[/\\]')).last,
      dimensions: w != null && h != null && w > 0 && h > 0 ? '$w×$h' : null,
      size: item.bytes == null ? null : mediaSize(item.bytes!),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final items = step.images.isEmpty
        ? [ToolImageItem(path: step.imagePath!)]
        : step.images;
    final images = items.map(_toImage).toList();
    final primary = images.first;
    final capture = step.toolName == 'screen.capture';
    final multi = images.length > 1;
    final title = capture
        ? '桌面截图已捕获'
        : multi
        ? '已生成 ${images.length} 张图片'
        : primary.name;
    final model = items.first.model?.trim();
    final meta = [
      ?primary.dimensions,
      ?primary.size,
      if (model != null && model.isNotEmpty) model else if (!capture) '图片已生成',
    ].join(' · ');

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 580),
        margin: const EdgeInsets.symmetric(vertical: 8),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Color.lerp(colors.card, colors.muted, .55),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (multi || capture)
              Padding(
                padding: const EdgeInsets.all(8),
                child: RunImageGrid(images: images, onReveal: onReveal),
              )
            else
              SizedBox(
                height: 208,
                child: RunImageTile(
                  image: primary,
                  featured: true,
                  onReveal: onReveal,
                ),
              ),
            Divider(height: 1, color: colors.border.withValues(alpha: .65)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final details = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Tooltip(
                        message: title,
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: colors.foreground,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Tooltip(
                          message: meta,
                          child: Text(
                            meta,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontFamily: 'Menlo',
                              color: colors.mutedForeground,
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                  final actions = Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _ImageAction(
                        icon: Icons.zoom_in_rounded,
                        label: multi ? '放大检视' : '放大',
                        onPressed: () =>
                            primary.preview(context, onReveal: onReveal),
                      ),
                      if (!capture)
                        _ImageAction(
                          icon: Icons.file_download_outlined,
                          label: multi ? '另存为' : '保存原图',
                          onPressed: () => primary.save(context),
                        ),
                      if (onReveal != null)
                        if (multi || capture)
                          _ImageAction(
                            icon: Icons.folder_open_rounded,
                            label: '打开目录',
                            onPressed: () => onReveal!(primary.path),
                          )
                        else
                          ZoraIconButton(
                            icon: Icons.folder_open_rounded,
                            size: 28,
                            tooltip: '打开目录',
                            onPressed: () => onReveal!(primary.path),
                          ),
                    ],
                  );
                  final minWidth =
                      (multi ? 445 : 380) *
                      MediaQuery.textScalerOf(context).scale(1);
                  if (constraints.maxWidth < minWidth) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [details, const SizedBox(height: 8), actions],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: details),
                      const SizedBox(width: 12),
                      actions,
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ImageAction extends StatelessWidget {
  const _ImageAction({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        minimumSize: const Size(0, 28),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: colors.card,
        foregroundColor: colors.foreground,
        side: BorderSide(color: colors.border),
        textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
        shape: const StadiumBorder(),
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 14),
      label: Text(label),
    );
  }
}
