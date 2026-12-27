/// Stitch Material You AG-UI 扁平流式消息组件库。
///
/// 对应 Stitch 项目 `5909700274640472040` 中三张 AG-UI 规范画布：
/// - 基础工作台：扁平 Markdown 流 + 闪烁光标 `▌`、工具流（Args + 折叠 Result）、State Delta、ErrorContainer + Retry
/// - Part A：用户附件/远程来源气泡、Step Pill、Skill 激活胶囊、Reasoning 左竖线折叠态 + encrypted 锁标、4 态 HITL 审批门禁、会话控制分隔条
/// - Part B：工具多态（流式参数/进度条/截图富媒体/局部失败/急停拦截）、注入黄牌、LocalOnly 隐私拦截、A2UI 动态容器
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smooth_markdown/flutter_smooth_markdown.dart';
import 'package:i18n/i18n.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/ui/components/components.dart';

import '../../../ui/widgets/app_toast.dart';
import 'run_image_result.dart';
import 'run_image_view.dart';
import 'timeline_builder.dart';
import 'tool_surface.dart';

const agUiSansFonts = [
  '-apple-system',
  'BlinkMacSystemFont',
  'PingFang SC',
  'Segoe UI',
  'Microsoft YaHei',
  'Roboto',
  'Noto Sans CJK SC',
  'sans-serif',
];

const agUiMonoFonts = [
  'SF Mono',
  'Menlo',
  'Monaco',
  'Consolas',
  'JetBrains Mono',
  'Courier New',
  'monospace',
];

/// Keeps brief measurements precise and rounds longer intervals to seconds.
String formatAgUiDuration(int? ms, AppLocalizations strings) {
  if (ms == null || ms < 0) return '';
  if (ms < 1000) return strings.runTimeMs(ms.toString());
  final seconds = ms / 1000;
  if (seconds < 59.95) {
    return strings.runTimeSeconds(seconds.toStringAsFixed(1));
  }
  final rounded = seconds.round();
  return strings.runTimeMinutes(rounded ~/ 60, rounded % 60);
}

/// 闪烁块状流式光标 `▌`（对齐 Stitch `TEXT_MESSAGE_CONTENT` 样式）。
class AgUiStreamingCursor extends StatefulWidget {
  final Color? color;
  const AgUiStreamingCursor({super.key, this.color});

  @override
  State<AgUiStreamingCursor> createState() => _AgUiStreamingCursorState();
}

class _AgUiStreamingCursorState extends State<AgUiStreamingCursor>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.color ?? ShadTheme.of(context).colorScheme.primary;
    return FadeTransition(
      opacity: _c,
      child: Text(
        '▌',
        style: TextStyle(
          color: c,
          fontWeight: FontWeight.w700,
          fontSize: 13,
          height: 1.0,
        ),
      ),
    );
  }
}

/// 1. 用户消息气泡（支持远程设备来源徽标与上传附件芯片）。
class AgUiUserBubble extends StatelessWidget {
  final String text;
  final String timeLabel;
  final bool isRemote;
  final List<MessageAttachment> attachments;

  const AgUiUserBubble({
    super.key,
    required this.text,
    required this.timeLabel,
    this.isRemote = false,
    this.attachments = const [],
  });

  Future<void> _copyMessage(BuildContext context) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (context.mounted) {
        AppToast.success(context, context.l10n.runMessageCopied);
      }
    } on PlatformException {
      if (context.mounted) AppToast.error(context, context.l10n.runCopyFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final primary = theme.colorScheme.primary;
    final hasMedia = attachments.isNotEmpty;
    final hasText = text.trim().isNotEmpty;

    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (isRemote)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: ZoraBadge(
                context.l10n.runRemoteCommand,
                tone: ZoraTone.info,
                leading: Icon(Icons.smartphone_rounded, size: 12),
              ),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: hasMedia
                    ? Color.alphaBlend(
                        primary.withValues(alpha: .09),
                        theme.colorScheme.accent.withValues(alpha: .55),
                      )
                    : primary.withValues(alpha: 0.14),
                borderRadius: hasMedia
                    ? const BorderRadius.all(Radius.circular(16))
                          .copyWith(bottomRight: const Radius.circular(6))
                    : const BorderRadius.only(
                        topLeft: Radius.circular(18),
                        topRight: Radius.circular(18),
                        bottomLeft: Radius.circular(18),
                        bottomRight: Radius.circular(6),
                      ),
                border: Border.all(color: primary.withValues(alpha: 0.22)),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 540),
                child: Padding(
                  padding: hasMedia
                      ? const EdgeInsets.all(12)
                      : const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (hasMedia) ...[
                        _UserAttachmentList(attachments: attachments),
                        if (hasText) const SizedBox(height: 10),
                      ],
                      if (hasText)
                        SelectionArea(
                          child: Text(
                            text,
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.48,
                              color: theme.colorScheme.foreground,
                              fontFamilyFallback: agUiSansFonts,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (!hasText) const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasText) ...[
                ZoraIconButton(
                  icon: LucideIcons.copy,
                  tooltip: context.l10n.runCopyMessage,
                  size: 24,
                  iconSize: 12,
                  onPressed: () => _copyMessage(context),
                ),
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(
                  timeLabel,
                  style: TextStyle(
                    fontSize: 10,
                    fontFamily: 'SF Mono',
                    fontFamilyFallback: agUiMonoFonts,
                    color: theme.colorScheme.mutedForeground,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _UserAttachmentList extends StatefulWidget {
  final List<MessageAttachment> attachments;

  const _UserAttachmentList({required this.attachments});

  @override
  State<_UserAttachmentList> createState() => _UserAttachmentListState();
}

class _UserAttachmentListState extends State<_UserAttachmentList> {
  // Streaming deltas rebuild the bubble. Probe a path only once per mount.
  final _available = <String, bool>{};

  String? _localPathFor(MessageAttachment attachment) {
    final raw = attachment.path?.trim();
    if (kIsWeb || !attachment.isImage || raw == null || raw.isEmpty) {
      return null;
    }
    if (raw.startsWith('file://')) {
      try {
        return Uri.parse(raw).toFilePath();
      } on UnsupportedError {
        return null;
      } on FormatException {
        return null;
      }
    }
    if (raw.contains('://') || raw.startsWith('data:')) return null;
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final images = <RunImage>[];
    final files = <MessageAttachment>[];
    for (final attachment in widget.attachments) {
      final path = _localPathFor(attachment);
      if (path != null &&
          _available.putIfAbsent(path, () => File(path).existsSync())) {
        images.add(
          RunImage(
            path: path,
            name: attachment.name,
            size: attachment.sizeLabel,
          ),
        );
      } else {
        files.add(attachment);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (images.isNotEmpty) RunImageGrid(images: images),
        if (images.isNotEmpty && files.isNotEmpty) const SizedBox(height: 10),
        if (files.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final file in files)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colors.card,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        file.isImage
                            ? Icons.broken_image_outlined
                            : Icons.description_outlined,
                        size: 16,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          file.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: colors.foreground,
                          ),
                        ),
                      ),
                      if (file.sizeLabel != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          file.sizeLabel!,
                          style: TextStyle(
                            fontFamily: 'Menlo',
                            fontSize: 10.5,
                            color: colors.mutedForeground,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

// Stitch Part A uses the same body face while streaming and after completion.
const _streamBody = TextStyle(
  fontFamily: 'PingFang SC',
  fontFamilyFallback: ['Microsoft YaHei', 'Inter', 'system-ui', 'sans-serif'],
  fontSize: 13,
  fontWeight: FontWeight.normal,
  letterSpacing: 0,
  height: 1.625,
);

const _streamCode = TextStyle(
  fontFamily: 'JetBrains Mono',
  fontFamilyFallback: ['SF Mono', 'Menlo', 'monospace'],
  fontSize: 11.5,
  letterSpacing: 0,
);

// SmoothMarkdown flattens plain Text into an unstyled span inside paragraphs.
// Return a span explicitly so inline code keeps its typeface and stays selectable.
class _StreamInlineCodeBuilder extends MarkdownWidgetBuilder {
  const _StreamInlineCodeBuilder();

  @override
  bool canBuild(MarkdownNode node) => node is InlineCodeNode;

  @override
  Widget build(
    MarkdownNode node,
    MarkdownStyleSheet styleSheet,
    MarkdownRenderContext context,
  ) => Text.rich(
    TextSpan(
      text: (node as InlineCodeNode).code,
      style: styleSheet.inlineCodeStyle,
    ),
  );
}

/// 2. 扁平流式助手正文（无外框气泡 + 尾部闪烁光标 `▌`）。
class AgUiFlatAssistantStream extends StatelessWidget {
  static final _builders = BuilderRegistry()
    ..register('inline_code', const _StreamInlineCodeBuilder());

  final String text;
  final bool streaming;

  const AgUiFlatAssistantStream({
    super.key,
    required this.text,
    this.streaming = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final fg = theme.colorScheme.foreground;
    final body = _streamBody.copyWith(color: fg);
    final heading = body.copyWith(fontWeight: FontWeight.bold, height: 1.4);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topLeft,
            child: SmoothMarkdown(
              data: text,
              selectable: true,
              useEnhancedComponents: true,
              builderRegistry: _builders,
              styleSheet:
                  MarkdownStyleSheet.fromBrightness(
                    theme.brightness,
                    baseStyle: body,
                  ).copyWith(
                    inlineCodeStyle: _streamCode.copyWith(
                      color: theme.colorScheme.primary,
                      backgroundColor: theme.colorScheme.muted,
                    ),
                    codeBlockStyle: _streamCode.copyWith(
                      color: fg,
                      height: 1.45,
                    ),
                    codeBlockPadding: const EdgeInsets.all(12),
                    codeBlockDecoration: BoxDecoration(
                      color: theme.colorScheme.muted.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: theme.colorScheme.border),
                    ),
                    h1Style: heading.copyWith(fontSize: 17),
                    h2Style: heading.copyWith(fontSize: 15),
                    h3Style: heading.copyWith(fontSize: 14),
                  ),
            ),
          ),
          if (streaming) ...[
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AgUiStreamingCursor(),
                const SizedBox(width: 6),
                Text(
                  context.l10n.runStreaming,
                  style: _streamBody.copyWith(
                    fontSize: 10.5,
                    color: theme.colorScheme.mutedForeground,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// 3. 推理流（左竖线装饰 + 完成后自动折叠为单行摘要 + encrypted 锁标）。
class AgUiReasoningStream extends StatefulWidget {
  final String text;
  final bool streaming;
  final int? durationMs;
  final bool hasEncrypted;

  const AgUiReasoningStream({
    super.key,
    required this.text,
    required this.streaming,
    this.durationMs,
    this.hasEncrypted = false,
  });

  @override
  State<AgUiReasoningStream> createState() => _AgUiReasoningStreamState();
}

class _AgUiReasoningStreamState extends State<AgUiReasoningStream> {
  bool? _expandedOverride;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final primary = theme.colorScheme.primary;
    final muted = theme.colorScheme.mutedForeground;
    // 流式时默认展开，结束后自动折叠为紧凑单行（用户点击可随时切换）
    final isExpanded =
        _expandedOverride ??
        (widget.streaming && widget.text.trim().isNotEmpty);
    final hasBody = widget.text.trim().isNotEmpty;
    final durLabel = formatAgUiDuration(widget.durationMs, context.l10n);
    final title = widget.streaming
        ? context.l10n.runReasoningStream
        : (durLabel.isNotEmpty
              ? context.l10n.runReasonedTime(durLabel)
              : context.l10n.runReasoned);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.only(left: 12, top: 2, bottom: 2),
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(
            color: widget.streaming
                ? primary.withValues(alpha: 0.7)
                : primary.withValues(alpha: 0.35),
            width: 2.2,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MouseRegion(
            cursor: hasBody
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: hasBody
                  ? () => setState(() => _expandedOverride = !isExpanded)
                  : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Icon(
                      Icons.lightbulb_outline_rounded,
                      size: 14,
                      color: primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Wrap(
                        alignment: WrapAlignment.start,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.foreground,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.muted,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              widget.streaming
                                  ? context.l10n.runStreaming
                                  : context.l10n.runCompleted,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontFamily: 'SF Mono',
                                fontFamilyFallback: agUiMonoFonts,
                                color: muted,
                              ),
                            ),
                          ),
                          if (widget.hasEncrypted) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.muted.withValues(
                                  alpha: 0.6,
                                ),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: theme.colorScheme.border,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.lock_outline,
                                    size: 10,
                                    color: muted,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    context.l10n.runEncryptionVerified,
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontFamily: 'SF Mono',
                                      fontFamilyFallback: agUiMonoFonts,
                                      color: muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (hasBody)
                      AnimatedRotation(
                        turns: isExpanded ? 0.5 : 0,
                        duration: const Duration(milliseconds: 180),
                        child: Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 16,
                          color: muted,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (hasBody)
            AnimatedCrossFade(
              firstChild: const SizedBox(width: double.infinity),
              secondChild: Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 4),
                child: Text(
                  widget.text,
                  style: _streamBody.copyWith(
                    fontSize: 11.5,
                    fontStyle: FontStyle.italic,
                    color: muted,
                  ),
                ),
              ),
              crossFadeState: isExpanded
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              duration: const Duration(milliseconds: 180),
              sizeCurve: Curves.easeOutCubic,
            ),
        ],
      ),
    );
  }
}

/// 4. 轻量路由/子步骤胶囊（step.finished）。
class AgUiStepPill extends StatelessWidget {
  final String stepName;
  final String summary;

  const AgUiStepPill({
    super.key,
    required this.stepName,
    required this.summary,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ZoraBadge(
          switch (stepName) {
            'task_route' => context.l10n.runRouting,
            'step' => context.l10n.runStep,
            _ => stepName,
          },
          detail: summary,
          dot: true,
        ),
      ),
    );
  }
}

/// 5. 多态工具调用流卡片（Args JSON + Progress + Collapsible Result + 截图/生图富媒体预览 + Failed/Denied）。
class AgUiToolCallCard extends StatefulWidget {
  final ProcessStep step;
  final void Function(String path)? onRevealArtifact;

  const AgUiToolCallCard({
    super.key,
    required this.step,
    this.onRevealArtifact,
  });

  @override
  State<AgUiToolCallCard> createState() => _AgUiToolCallCardState();
}

class _AgUiToolCallCardState extends State<AgUiToolCallCard> {
  bool _resultExpanded = true;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final step = widget.step;
    final primary = theme.colorScheme.primary;
    final muted = theme.colorScheme.mutedForeground;
    final cleanName = step.isImageGeneration
        ? context.l10n.runGenerateImageTitle
        : step.title.replaceFirst('${context.l10n.runTool} · ', '');

    // 局部失败（柔和橙色）vs 策略/急停拦截（中性灰）
    if (step.status == ProcessStepStatus.failed ||
        step.status == ProcessStepStatus.denied) {
      final isDenied = step.status == ProcessStepStatus.denied;
      final bg = isDenied
          ? theme.colorScheme.muted.withValues(alpha: 0.7)
          : Colors.orange.withValues(alpha: 0.1);
      final border = isDenied
          ? theme.colorScheme.border
          : Colors.orange.withValues(alpha: 0.35);
      final accent = isDenied ? muted : Colors.orange.shade800;

      return Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isDenied ? Icons.block_rounded : Icons.warning_amber_rounded,
                  size: 14,
                  color: accent,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    cleanName,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      fontFamily: 'SF Mono',
                      fontFamilyFallback: agUiMonoFonts,
                      color: accent,
                    ),
                  ),
                ),
                ZoraBadge(
                  isDenied
                      ? context.l10n.runBlocked
                      : context.l10n.runExecutionFailed,
                  tone: isDenied ? ZoraTone.neutral : ZoraTone.warning,
                ),
              ],
            ),
            if (step.detail != null && step.detail!.trim().isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                step.detail!,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontFamily: 'SF Mono',
                  fontFamilyFallback: agUiMonoFonts,
                  color: theme.colorScheme.foreground.withValues(alpha: 0.85),
                ),
              ),
            ],
          ],
        ),
      );
    }

    final isRunning = step.isInFlight;
    final hasImages =
        step.images.isNotEmpty || (step.imagePath?.isNotEmpty ?? false);
    if (step.isImageGeneration && (isRunning || hasImages)) {
      return RunImageResult(step: step, onReveal: widget.onRevealArtifact);
    }
    final durStr = formatAgUiDuration(step.durationMs, context.l10n);
    final statusBadgeText = isRunning
        ? context.l10n.runExecuting
        : (durStr.isNotEmpty
              ? context.l10n.runExecutionTime(durStr)
              : context.l10n.runExecutionSuccess);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            runSpacing: 4,
            children: [
              ZoraBadge(
                cleanName,
                tone: ZoraTone.info,
                leading: Icon(
                  Icons.settings_rounded,
                  size: 12,
                  color: ZoraPalette.of(context).tone(ZoraTone.info).ink,
                ),
              ),
              ZoraBadge(
                statusBadgeText,
                tone: isRunning ? ZoraTone.info : ZoraTone.success,
                leading: isRunning
                    ? SizedBox.square(
                        dimension: 10,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.5,
                          color: primary,
                        ),
                      )
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.muted.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: theme.colorScheme.border.withValues(alpha: 0.8),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (step.argsJson != null && step.argsJson!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.l10n.runArguments,
                          style: TextStyle(
                            fontSize: 9.5,
                            letterSpacing: 0.6,
                            fontFamily: 'SF Mono',
                            fontFamilyFallback: agUiMonoFonts,
                            color: muted,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          step.argsJson!,
                          maxLines: 6,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            height: 1.4,
                            fontFamily: 'SF Mono',
                            fontFamilyFallback: agUiMonoFonts,
                            color: theme.colorScheme.foreground,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (step.progress != null || step.progressMessage != null) ...[
                  if (step.argsJson != null)
                    Divider(height: 1, color: theme.colorScheme.border),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                step.progressMessage ??
                                    context.l10n.runExecutingProgress,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontFamily: 'SF Mono',
                                  fontFamilyFallback: agUiMonoFonts,
                                  color: muted,
                                ),
                              ),
                            ),
                            if (step.progress != null)
                              Text(
                                '${(step.progress! * 100).round()}%',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: 'SF Mono',
                                  fontFamilyFallback: agUiMonoFonts,
                                  color: primary,
                                ),
                              ),
                          ],
                        ),
                        if (step.progress != null) ...[
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: ZoraProgress(value: step.progress),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (hasImages)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: RunImageResult(
                      step: step,
                      onReveal: widget.onRevealArtifact,
                    ),
                  )
                else if (step.resultPreview != null &&
                    step.resultPreview!.trim().isNotEmpty) ...[
                  if (step.argsJson != null)
                    Divider(height: 1, color: theme.colorScheme.border),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () =>
                          setState(() => _resultExpanded = !_resultExpanded),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              context.l10n.runToolResultPreview,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: muted,
                              ),
                            ),
                            Icon(
                              _resultExpanded
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              size: 16,
                              color: muted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (_resultExpanded)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 9),
                      child: Text(
                        step.resultPreview!,
                        maxLines: 5,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.4,
                          fontFamily: 'SF Mono',
                          fontFamilyFallback: agUiMonoFonts,
                          color: muted,
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 6. 安全黄牌提示条（security.injection_hint）与隐私拦截卡（policy.violation）。
class AgUiSecurityBanner extends StatelessWidget {
  final TimelineSecurityAlert alert;

  const AgUiSecurityBanner({super.key, required this.alert});

  @override
  Widget build(BuildContext context) {
    final violation = alert.kind == SecurityAlertKind.policyViolation;
    final tone = violation ? ZoraTone.danger : ZoraTone.warning;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: ZoraAlert(
        alert.detail,
        title: alert.title,
        tone: tone,
        icon: violation ? Icons.lock_outline_rounded : Icons.shield_outlined,
        tag: alert.ruleTag,
      ),
    );
  }
}

/// 7. 状态增量更新网格（state.delta / STATE_DELTA）。
class AgUiStateDeltaCard extends StatelessWidget {
  final TimelineStateDelta delta;

  const AgUiStateDeltaCard({super.key, required this.delta});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final primary = theme.colorScheme.primary;
    final muted = theme.colorScheme.mutedForeground;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: theme.colorScheme.border.withValues(alpha: 0.6),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                context.l10n.runStateDelta,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.foreground,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: theme.colorScheme.muted,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  context.l10n.runChangeCount(delta.entries.length),
                  style: TextStyle(
                    fontSize: 9.5,
                    fontFamily: 'SF Mono',
                    fontFamilyFallback: agUiMonoFonts,
                    color: muted,
                  ),
                ),
              ),
              if (delta.rev != null)
                Text(
                  context.l10n.runRevision(delta.rev!),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontFamily: 'SF Mono',
                    fontFamilyFallback: agUiMonoFonts,
                    color: muted,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: theme.colorScheme.muted.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Wrap(
              spacing: 18,
              runSpacing: 6,
              children: [
                for (final entry in delta.entries)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${entry.key}: ',
                        style: TextStyle(
                          fontSize: 11,
                          fontFamily: 'SF Mono',
                          fontFamilyFallback: agUiMonoFonts,
                          color: muted,
                        ),
                      ),
                      if (entry.previous != null) ...[
                        Text(
                          entry.previous!,
                          style: TextStyle(
                            fontSize: 11,
                            fontFamily: 'SF Mono',
                            fontFamilyFallback: agUiMonoFonts,
                            decoration: TextDecoration.lineThrough,
                            color: muted,
                          ),
                        ),
                        Text(
                          ' → ',
                          style: TextStyle(
                            fontSize: 11,
                            color: primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      Text(
                        entry.current,
                        style: TextStyle(
                          fontSize: 11,
                          fontFamily: 'SF Mono',
                          fontFamilyFallback: agUiMonoFonts,
                          fontWeight: FontWeight.w600,
                          color: primary,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 8. 可恢复/致命错误横幅（ErrorContainer + 错误码 + 重试按钮）。
class AgUiErrorBanner extends StatelessWidget {
  final TimelineMetaFailed item;
  final String timeLabel;
  final VoidCallback? onRetry;

  const AgUiErrorBanner({
    super.key,
    required this.item,
    required this.timeLabel,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ZoraAlert(
        item.error,
        tone: ZoraTone.danger,
        title: item.recoverable
            ? context.l10n.runRecoverableError
            : context.l10n.runFailedTime(timeLabel),
        tag: item.code,
        trailing: onRetry == null
            ? null
            : ZoraIconButton.retry(
                tooltip: context.l10n.appRetry,
                onPressed: onRetry,
              ),
      ),
    );
  }
}

/// 9. 会话内模型切换分隔线（run.model_changed）。
class AgUiModelChangedDivider extends StatelessWidget {
  final String modelLabel;

  const AgUiModelChangedDivider({super.key, required this.modelLabel});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        spacing: 10,
        children: [
          Expanded(child: Divider(height: 1, color: theme.colorScheme.border)),
          Flexible(
            flex: 5,
            child: ZoraBadge(context.l10n.runModelChanged(modelLabel)),
          ),
          Expanded(child: Divider(height: 1, color: theme.colorScheme.border)),
        ],
      ),
    );
  }
}

/// 10. 流式暂停内联横条（run.paused）与继续按钮。
class AgUiPausedBanner extends StatelessWidget {
  final VoidCallback? onResume;

  const AgUiPausedBanner({super.key, this.onResume});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ZoraAlert(
        context.l10n.runPausedContext,
        tone: ZoraTone.warning,
        icon: Icons.pause_circle_outline_rounded,
        trailing: onResume == null
            ? null
            : ZoraButton(
                small: true,
                onPressed: onResume,
                child: Text(context.l10n.runContinueGenerating),
              ),
      ),
    );
  }
}

/// 11. 单轮完成收尾条（run.completed + 耗时 + 工具数 + 复制）。
class AgUiCompletedFooter extends StatelessWidget {
  final String timeLabel;
  final int? durationMs;
  final int toolCount;
  final String? copyText;
  final VoidCallback? onRetry;

  const AgUiCompletedFooter({
    super.key,
    required this.timeLabel,
    this.durationMs,
    this.toolCount = 0,
    this.copyText,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final primary = theme.colorScheme.primary;
    final muted = theme.colorScheme.mutedForeground;
    final dur = formatAgUiDuration(durationMs, context.l10n);

    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 10),
      padding: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: theme.colorScheme.border.withValues(alpha: 0.55),
          ),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.check_circle_rounded, size: 13, color: primary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              [
                context.l10n.runCompleted,
                timeLabel,
                if (dur.isNotEmpty) dur,
                if (toolCount > 0) context.l10n.runToolSteps(toolCount),
              ].join(' · '),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: muted,
              ),
            ),
          ),
          if (onRetry != null)
            ZoraIconButton.retry(
              tooltip: context.l10n.appRetry,
              onPressed: onRetry,
            ),
          if (copyText != null && copyText!.trim().isNotEmpty)
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: copyText!));
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.copy_rounded, size: 12, color: muted),
                      const SizedBox(width: 4),
                      Text(
                        context.l10n.runCopy,
                        style: TextStyle(fontSize: 11, color: muted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 12. 受控 A2UI / GenUI 容器与校验降级条（ui.render_requested / ui.validation_failed）。
class AgUiGenUiCard extends StatelessWidget {
  final TimelineGenUiCard card;

  const AgUiGenUiCard({super.key, required this.card});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final primary = theme.colorScheme.primary;
    final muted = theme.colorScheme.mutedForeground;

    if (card.schema == 'a2ui-surface' && !card.validationFailed) {
      return ToolSurface(key: ValueKey(card.eventId), content: card.props);
    }
    if (card.validationFailed) {
      return Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: theme.colorScheme.muted.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: theme.colorScheme.border),
        ),
        child: Row(
          children: [
            Icon(Icons.verified_user_outlined, size: 14, color: muted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                context.l10n.runA2uiRejected(
                  card.component,
                  switch (card.errorMessage) {
                    null || 'UI_COMPONENT_NOT_ALLOWED' =>
                      context.l10n.runComponentBlocked,
                    final message => message,
                  },
                ),
                style: TextStyle(fontSize: 11, color: muted),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: primary.withValues(alpha: 0.35), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: primary.withValues(alpha: 0.1),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(12),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.auto_awesome_rounded, size: 14, color: primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    context.l10n.runA2uiComponent(card.component),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.foreground,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.card,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: primary.withValues(alpha: 0.2)),
                  ),
                  child: Text(
                    card.schema,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontFamily: 'SF Mono',
                      fontFamilyFallback: agUiMonoFonts,
                      color: primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              card.props.isEmpty
                  ? context.l10n.runAwaitInput
                  : card.props.entries
                        .map((e) => '${e.key}: ${e.value}')
                        .join('\n'),
              style: TextStyle(
                fontSize: 11.5,
                height: 1.45,
                fontFamily: 'SF Mono',
                fontFamilyFallback: agUiMonoFonts,
                color: theme.colorScheme.foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
