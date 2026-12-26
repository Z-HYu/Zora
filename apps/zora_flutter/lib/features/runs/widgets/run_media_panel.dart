import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../agent_client/event_reducer.dart';
import '../../../ui/widgets/app_toast.dart';
import '../../../ui/widgets/zora_icon_button.dart';
import '../media_input.dart';
import '../run_media.dart';
import 'media_drop_zone.dart';
import 'run_image_result.dart';
import 'run_image_view.dart';
import 'timeline_builder.dart';

class RunMediaPanel extends StatefulWidget {
  const RunMediaPanel({
    super.key,
    required this.title,
    required this.timeline,
    required this.onClose,
    this.onAttach,
    this.onReveal,
  });

  final Widget title;
  final RunTimelineState timeline;
  final VoidCallback onClose;
  final ValueChanged<List<PlatformFile>>? onAttach;
  final ValueChanged<String>? onReveal;

  @override
  State<RunMediaPanel> createState() => _RunMediaPanelState();
}

class _RunMediaPanelState extends State<RunMediaPanel> {
  final _projector = TimelineProjector();
  late RunMedia _media = RunMedia.fromItems(
    _projector.project(widget.timeline),
  );
  final _focus = FocusNode();

  @override
  void didUpdateWidget(RunMediaPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (RunMedia.changed(oldWidget.timeline, widget.timeline)) {
      _media = RunMedia.fromItems(_projector.project(widget.timeline));
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _attach(
    Future<List<PlatformFile>?> Function() load,
    String empty,
  ) async {
    if (widget.onAttach == null) return;
    try {
      final files = await load();
      if (!mounted || files == null) return;
      if (files.isEmpty) {
        AppToast.info(context, empty);
      } else {
        widget.onAttach?.call(files);
      }
    } catch (_) {
      if (mounted) AppToast.error(context, '无法读取附件，请检查文件和访问权限');
    }
  }

  void _pick() => _attach(
    () async => (await FilePicker.pickFiles(allowMultiple: true))?.files,
    '未选择文件',
  );

  void _paste() => _attach(MediaInput.paste, '剪贴板里没有可用的图片或文件');

  void _insert(List<String> paths) =>
      _attach(() => MediaInput.fromPaths(paths), '无法添加文件，请确认文件存在且可读取');

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final enabled = widget.onAttach != null;
    final slots = _media.slots;
    final files = _media.files;
    final caption = TextStyle(fontSize: 11, color: colors.mutedForeground);
    return CallbackShortcuts(
      bindings: {
        if (enabled) ...{
          const SingleActivator(LogicalKeyboardKey.keyV, meta: true): _paste,
          const SingleActivator(LogicalKeyboardKey.keyV, control: true): _paste,
        },
      },
      child: Focus(
        focusNode: _focus,
        child: Listener(
          onPointerDown: (_) => _focus.requestFocus(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 10, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: widget.title),
                        ZoraIconButton(
                          icon: Icons.content_paste_rounded,
                          size: 28,
                          iconSize: 14,
                          tooltip: '粘贴图片或文件',
                          onPressed: enabled ? _paste : null,
                        ),
                        ZoraIconButton(
                          icon: Icons.chevron_right_rounded,
                          size: 28,
                          iconSize: 16,
                          tooltip: '收起侧栏',
                          onPressed: widget.onClose,
                        ),
                      ],
                    ),
                    Text('支持拖拽上传、剪贴板粘贴与点击插入', style: caption),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.all(14),
                      sliver: SliverToBoxAdapter(
                        child: MediaDropZone(
                          enabled: enabled,
                          onPick: _pick,
                          onDrop: _insert,
                        ),
                      ),
                    ),
                    _SectionTitle(
                      '本会话媒体 (${_media.images.length})',
                      hint: _media.images.isEmpty ? null : '点击查看大图',
                    ),
                    if (slots.isEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 20,
                            horizontal: 14,
                          ),
                          child: Text(
                            '发送或生成的图片会显示在这里',
                            textAlign: TextAlign.center,
                            style: caption,
                          ),
                        ),
                      ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                      sliver: SliverGrid.builder(
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              crossAxisSpacing: 8,
                              mainAxisSpacing: 8,
                              mainAxisExtent: 106,
                            ),
                        itemCount: slots.length,
                        itemBuilder: (context, index) {
                          final slot = slots[index];
                          if (slot.pending case final step?) {
                            return ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Column(
                                children: [
                                  Expanded(
                                    child: ImageGenerationProgress(
                                      step: step,
                                      compact: true,
                                    ),
                                  ),
                                  SizedBox(
                                    height: 24,
                                    child: Center(
                                      child: Text(
                                        step.progress == null
                                            ? '生成中…'
                                            : '生成中 ${(step.progress! * 100).round()}%',
                                        style: caption,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }
                          final image = slot.image!;
                          return _Thumbnail(
                            image: image,
                            onReveal: widget.onReveal,
                            onInsert: enabled
                                ? () => _insert([image.path])
                                : null,
                          );
                        },
                      ),
                    ),
                    if (files.isNotEmpty) ...[
                      _SectionTitle(
                        '会话附件 (${files.length})',
                        hint: enabled ? '点击插入' : null,
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                        sliver: SliverList.separated(
                          itemCount: files.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final file = files[index];
                            return _FileTile(
                              file: file,
                              onInsert: enabled && file.path != null
                                  ? () => _insert([file.path!])
                                  : null,
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.hint});
  final String title;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: colors.foreground,
                ),
              ),
            ),
            if (hint != null)
              Text(
                hint!,
                style: TextStyle(fontSize: 11, color: colors.mutedForeground),
              ),
          ],
        ),
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.image, this.onReveal, this.onInsert});
  final RunImage image;
  final ValueChanged<String>? onReveal;
  final VoidCallback? onInsert;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    return Material(
      color: Color.lerp(colors.card, colors.muted, .55),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Expanded(
            child: InkWell(
              mouseCursor: SystemMouseCursors.click,
              onTap: () => image.preview(context, onReveal: onReveal),
              child: Image.file(
                File(image.path),
                cacheWidth: (128 * MediaQuery.devicePixelRatioOf(context))
                    .ceil(),
                width: double.infinity,
                height: double.infinity,
                fit: BoxFit.cover,
                semanticLabel: '预览 ${image.name}',
                errorBuilder: (_, _, _) => Center(
                  child: Text(
                    '图片不可用',
                    style: TextStyle(
                      fontSize: 11,
                      color: colors.mutedForeground,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 8, right: 3),
            child: SizedBox(
              height: 24,
              child: Row(
                children: [
                  Expanded(
                    child: Tooltip(
                      message: image.name,
                      child: Text(
                        image.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          color: colors.foreground,
                        ),
                      ),
                    ),
                  ),
                  if (onInsert != null)
                    ZoraIconButton(
                      icon: Icons.add_rounded,
                      tooltip: '插入 ${image.name}',
                      size: 22,
                      iconSize: 14,
                      onPressed: onInsert,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FileTile extends StatelessWidget {
  const _FileTile({required this.file, this.onInsert});
  final MessageAttachment file;
  final VoidCallback? onInsert;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    return Material(
      color: Color.lerp(colors.card, colors.muted, .55),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        mouseCursor: onInsert == null
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
        onTap: onInsert,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Icon(
                file.isImage
                    ? Icons.image_outlined
                    : Icons.description_outlined,
                size: 16,
                color: colors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: colors.foreground),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                file.path == null ? '本地不可用' : file.sizeLabel ?? '',
                style: TextStyle(fontSize: 10, color: colors.mutedForeground),
              ),
              if (onInsert != null) ...[
                const SizedBox(width: 6),
                Icon(
                  Icons.add_rounded,
                  size: 15,
                  color: colors.mutedForeground,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
