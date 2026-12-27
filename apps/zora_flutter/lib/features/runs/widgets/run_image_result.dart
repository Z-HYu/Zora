import 'dart:math' as math;

import 'package:zora_flutter/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:zora_flutter/ui/components/components.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'run_image_view.dart';
import 'timeline_builder.dart';

/// Inert until the corresponding tool completes. Never simulate a percentage.
class ImageGenerationProgress extends StatelessWidget {
  const ImageGenerationProgress({
    super.key,
    required this.step,
    this.compact = false,
  });

  final ProcessStep step;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final progress = step.progress;
    final message = step.progressMessage?.trim();
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(colors.card, colors.primary, .04)!,
            Color.lerp(colors.muted, colors.primary, .09)!,
            colors.card,
          ],
        ),
      ),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: compact ? 72 : 156,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.auto_awesome_outlined,
                  color: colors.primary,
                  size: compact ? 19 : 30,
                ),
                SizedBox(height: compact ? 10 : 18),
                ZoraProgress(
                  value: progress,
                  semanticsLabel: context.l10n.runGeneratingImage,
                ),
                if (!compact || progress != null) const SizedBox(height: 8),
                if (!compact)
                  Text(
                    message != null && message.isNotEmpty
                        ? message
                        : step.status == ProcessStepStatus.pending
                        ? context.l10n.runWaitingForImage
                        : context.l10n.runGeneratingImageProgress,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: colors.foreground),
                  ),
                if (progress != null)
                  Text(
                    '${(progress * 100).round()}%',
                    style: TextStyle(fontSize: 12, color: colors.primary),
                  ),
              ],
            ),
          ),
        ),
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
      model: item.model?.trim(),
      size: item.bytes == null ? null : mediaSize(item.bytes!),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pending = step.isImageGeneration && step.isInFlight;
    final layout = step.imageLayout;
    final items = pending
        ? const <ToolImageItem>[]
        : step.images.isEmpty
        ? [ToolImageItem(path: step.imagePath!)]
        : step.images;
    final count = pending ? layout.count : items.length;

    Widget buildTile(BuildContext context, int index) {
      if (pending) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: ImageGenerationProgress(step: step, compact: count > 1),
        );
      }
      return RunImageTile(
        image: _toImage(items[index]),
        featured: true,
        fallbackAspectRatio: layout.aspectRatio,
        onReveal: onReveal,
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (step.isCapture) ...[
                Text(
                  context.l10n.runScreenCaptured,
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 6),
              ],
              if (count > 1)
                RunImageGridLayout(
                  count: count,
                  aspectRatio: layout.aspectRatio,
                  itemBuilder: buildTile,
                )
              else
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: math.min(
                      340,
                      MediaQuery.sizeOf(context).height * .7,
                    ),
                  ),
                  child: pending
                      ? AspectRatio(
                          aspectRatio: layout.aspectRatio,
                          child: buildTile(context, 0),
                        )
                      : buildTile(context, 0),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
