/// Stitch Material You AG-UI 扁平流式消息组件库。
///
/// 对应 Stitch 项目 `5909700274640472040` 中三张 AG-UI 规范画布：
/// - 基础工作台：扁平 Markdown 流 + 闪烁光标 `▌`、工具流（Args + 折叠 Result）、State Delta、ErrorContainer + Retry
/// - Part A：用户附件/远程来源气泡、Step Pill、Skill 激活胶囊、Reasoning 左竖线折叠态 + encrypted 锁标、4 态 HITL 审批门禁、会话控制分隔条
/// - Part B：工具多态（流式参数/进度条/截图富媒体/局部失败/急停拦截）、注入黄牌、LocalOnly 隐私拦截、A2UI 动态容器
library;

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smooth_markdown/flutter_smooth_markdown.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../ui/widgets/app_toast.dart';
import 'timeline_builder.dart';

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

String formatAgUiDuration(int? ms) {
  if (ms == null || ms < 0) return '';
  if (ms < 1000) return '${ms}ms';
  final sec = ms / 1000;
  if (sec < 60) return '${sec.toStringAsFixed(1)}s';
  final m = sec ~/ 60;
  final s = (sec % 60).round();
  return '${m}m ${s}s';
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

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final primary = theme.colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (isRemote)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: theme.colorScheme.muted.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: theme.colorScheme.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.smartphone_rounded, size: 12, color: primary),
                    const SizedBox(width: 4),
                    Text(
                      '远程加密指令 · scope: remote',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: primary.withValues(alpha: 0.14),
                borderRadius: const BorderRadius.only(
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (attachments.isNotEmpty) ...[
                        _UserAttachmentList(attachments: attachments),
                        if (text.trim().isNotEmpty) const SizedBox(height: 8),
                      ],
                      if (text.trim().isNotEmpty)
                        Text(
                          text,
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.48,
                            color: theme.colorScheme.foreground,
                            fontFamilyFallback: agUiSansFonts,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            timeLabel,
            style: TextStyle(
              fontSize: 10,
              fontFamily: 'SF Mono',
              fontFamilyFallback: agUiMonoFonts,
              color: theme.colorScheme.mutedForeground,
            ),
          ),
        ],
      ),
    );
  }
}

class _UserAttachmentList extends StatelessWidget {
  final List<MessageAttachment> attachments;

  const _UserAttachmentList({required this.attachments});

  String? _localPathFor(MessageAttachment a) {
    final raw = a.path?.trim();
    if (raw == null || raw.isEmpty) return null;
    if (raw.startsWith('file://')) {
      return Uri.tryParse(raw)?.toFilePath() ?? raw.substring(7);
    }
    return raw;
  }

  void _openImagePreview(BuildContext context, MessageAttachment a, String path) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920, maxHeight: 720),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        a.sizeLabel != null
                            ? '${a.name} · ${a.sizeLabel}'
                            : a.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: InteractiveViewer(
                    child: Image.file(
                      File(path),
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => _MissingImagePlaceholder(
                        width: 320,
                        height: 200,
                        path: path,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final primary = theme.colorScheme.primary;
    final imageItems = <(MessageAttachment, String)>[];
    final chipItems = <MessageAttachment>[];

    for (final a in attachments) {
      final path = _localPathFor(a);
      if (a.isImage && !kIsWeb && path != null && File(path).existsSync()) {
        imageItems.add((a, path));
      } else {
        chipItems.add(a);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (imageItems.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (a, path) in imageItems)
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => _openImagePreview(context, a, path),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: 200,
                        maxHeight: 150,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.file(
                          File(path),
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => _MissingImagePlaceholder(
                            width: 140,
                            height: 100,
                            path: path,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        if (imageItems.isNotEmpty && chipItems.isNotEmpty)
          const SizedBox(height: 6),
        if (chipItems.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final a in chipItems)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.card.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: theme.colorScheme.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        a.isImage
                            ? Icons.image_outlined
                            : Icons.description_outlined,
                        size: 13,
                        color: primary,
                      ),
                      const SizedBox(width: 5),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 180),
                        child: Text(
                          a.name,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: theme.colorScheme.foreground,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// 2. 扁平流式助手正文（无外框气泡 + 尾部闪烁光标 `▌`）。
class AgUiFlatAssistantStream extends StatelessWidget {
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
              styleSheet:
                  MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
                paragraphStyle: TextStyle(
                  color: fg,
                  fontSize: 13.5,
                  height: 1.55,
                  fontFamilyFallback: agUiSansFonts,
                ),
                listBulletStyle: TextStyle(color: fg, fontSize: 13.5),
                inlineCodeStyle: TextStyle(
                  color: theme.colorScheme.primary,
                  backgroundColor: theme.colorScheme.muted,
                  fontFamily: 'SF Mono',
                  fontFamilyFallback: agUiMonoFonts,
                  fontSize: 12,
                ),
                codeBlockStyle: TextStyle(
                  color: fg,
                  fontFamily: 'SF Mono',
                  fontFamilyFallback: agUiMonoFonts,
                  fontSize: 11.5,
                  height: 1.45,
                ),
                codeBlockPadding: const EdgeInsets.all(12),
                codeBlockDecoration: BoxDecoration(
                  color: theme.colorScheme.muted.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: theme.colorScheme.border),
                ),
                h1Style: TextStyle(
                  color: fg,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  fontFamilyFallback: agUiSansFonts,
                ),
                h2Style: TextStyle(
                  color: fg,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  fontFamilyFallback: agUiSansFonts,
                ),
                h3Style: TextStyle(
                  color: fg,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  fontFamilyFallback: agUiSansFonts,
                ),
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
                  '流式输出中',
                  style: TextStyle(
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
        _expandedOverride ?? (widget.streaming && widget.text.trim().isNotEmpty);
    final hasBody = widget.text.trim().isNotEmpty;
    final durLabel = formatAgUiDuration(widget.durationMs);
    final title = widget.streaming
        ? '深度思考流'
        : (durLabel.isNotEmpty ? '已深度思考 ($durLabel)' : '已深度思考');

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
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.foreground,
                      ),
                    ),
                    const SizedBox(width: 8),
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
                            ? 'REASONING_DELTA'
                            : 'REASONING_COMPLETED',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontFamily: 'SF Mono',
                          fontFamilyFallback: agUiMonoFonts,
                          color: muted,
                        ),
                      ),
                    ),
                    if (widget.hasEncrypted) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.muted.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: theme.colorScheme.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.lock_outline, size: 10, color: muted),
                            const SizedBox(width: 3),
                            Text(
                              'encrypted 已校验',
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
                    const Spacer(),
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
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.5,
                    fontStyle: FontStyle.italic,
                    fontFamily: 'SF Mono',
                    fontFamilyFallback: agUiMonoFonts,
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
    final theme = ShadTheme.of(context);
    final primary = theme.colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: theme.colorScheme.muted.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: theme.colorScheme.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: primary,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                stepName == 'task_route' ? '路由判定' : stepName,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.foreground,
                ),
              ),
              if (summary.isNotEmpty) ...[
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    summary,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontFamily: 'SF Mono',
                      fontFamilyFallback: agUiMonoFonts,
                      color: theme.colorScheme.mutedForeground,
                    ),
                  ),
                ),
              ],
            ],
          ),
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
    final cleanName = step.title.replaceFirst('工具 · ', '');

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
                    '$cleanName · ${isDenied ? '已被策略拦截' : '执行失败'}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      fontFamily: 'SF Mono',
                      fontFamilyFallback: agUiMonoFonts,
                      color: accent,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    isDenied ? 'tool.denied' : 'tool.failed',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontFamily: 'SF Mono',
                      fontFamilyFallback: agUiMonoFonts,
                      color: accent,
                    ),
                  ),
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

    final isRunning = step.status == ProcessStepStatus.running ||
        step.status == ProcessStepStatus.pending;
    final durStr = formatAgUiDuration(step.durationMs);
    final statusBadgeText = isRunning
        ? '执行中'
        : (durStr.isNotEmpty ? '✓ 执行成功 ($durStr)' : '✓ 执行成功');
    final statusBadgeBg = isRunning
        ? primary.withValues(alpha: 0.14)
        : const Color(0xFF10B981).withValues(alpha: 0.14);
    final statusBadgeFg = isRunning ? primary : const Color(0xFF047857);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.settings_rounded, size: 12, color: primary),
                    const SizedBox(width: 5),
                    Text(
                      cleanName,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        fontFamily: 'SF Mono',
                        fontFamilyFallback: agUiMonoFonts,
                        color: theme.colorScheme.foreground,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusBadgeBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isRunning) ...[
                      SizedBox(
                        width: 10,
                        height: 10,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.5,
                          color: statusBadgeFg,
                        ),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      statusBadgeText,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: statusBadgeFg,
                      ),
                    ),
                  ],
                ),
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
                          'ARGUMENTS',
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
                                step.progressMessage ?? '执行中…',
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
                            child: LinearProgressIndicator(
                              value: step.progress,
                              minHeight: 5,
                              backgroundColor: theme.colorScheme.border,
                              valueColor: AlwaysStoppedAnimation(primary),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (step.images.isNotEmpty ||
                    (step.imagePath != null && step.imagePath!.isNotEmpty)) ...[
                  if (step.argsJson != null)
                    Divider(height: 1, color: theme.colorScheme.border),
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: _ToolImagesPreview(
                      images: step.images.isNotEmpty
                          ? step.images
                          : [ToolImageItem(path: step.imagePath!)],
                      isScreenCapture: step.toolName == 'screen.capture',
                      fallbackMetaLabel: step.detail ?? 'PNG',
                      onRevealArtifact: widget.onRevealArtifact,
                    ),
                  ),
                ] else if (step.resultPreview != null &&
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
                              '工具返回结果预览 (TOOL_CALL_RESULT)',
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

class _ToolImagesPreview extends StatelessWidget {
  final List<ToolImageItem> images;
  final bool isScreenCapture;
  final String fallbackMetaLabel;
  final void Function(String path)? onRevealArtifact;

  const _ToolImagesPreview({
    required this.images,
    required this.isScreenCapture,
    required this.fallbackMetaLabel,
    this.onRevealArtifact,
  });

  String _fileName(String rawPath) {
    final normalized = rawPath.replaceAll('\\', '/');
    final idx = normalized.lastIndexOf('/');
    return idx >= 0 ? normalized.substring(idx + 1) : normalized;
  }

  Future<void> _saveImage(BuildContext context, ToolImageItem img) async {
    try {
      final file = File(img.path);
      if (!file.existsSync()) {
        if (context.mounted) {
          AppToast.error(context, '原图片文件已不存在或已被清理');
        }
        return;
      }
      final bytes = await file.readAsBytes();
      final savedPath = await FilePicker.saveFile(
        dialogTitle: '另存为图片',
        fileName: _fileName(img.path),
        bytes: bytes,
      );
      if (!context.mounted) return;
      if (savedPath != null || kIsWeb) {
        AppToast.success(context, '图片已保存');
      }
    } catch (e) {
      if (context.mounted) {
        AppToast.error(context, '保存失败: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final primary = images.first;
    final metaLabel = primary.sizeLabel.isNotEmpty
        ? primary.sizeLabel
        : fallbackMetaLabel;
    final titleText = isScreenCapture
        ? '桌面截图已捕获'
        : images.length > 1
        ? '已生成 ${images.length} 张图片'
        : '图片已生成';

    // Screen capture or multiple images: compact thumbnail strip / wrap grid
    if (isScreenCapture || images.length > 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final img in images)
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => _openPreviewDialog(context, img),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.file(
                        File(img.path),
                        width: isScreenCapture ? 140 : 156,
                        height: isScreenCapture ? 86 : 156,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _MissingImagePlaceholder(
                          width: isScreenCapture ? 140 : 156,
                          height: isScreenCapture ? 86 : 156,
                          path: img.path,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titleText,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.foreground,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      primary.model != null && primary.model!.isNotEmpty
                          ? '${primary.model} · $metaLabel'
                          : metaLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontFamily: 'SF Mono',
                        fontFamilyFallback: agUiMonoFonts,
                        color: theme.colorScheme.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
              ShadButton.outline(
                size: ShadButtonSize.sm,
                onPressed: () => _openPreviewDialog(context, primary),
                child: const Text('放大检视'),
              ),
              if (!isScreenCapture) ...[
                const SizedBox(width: 6),
                ShadButton.outline(
                  size: ShadButtonSize.sm,
                  onPressed: () => _saveImage(context, primary),
                  child: const Text('另存为'),
                ),
              ],
              if (onRevealArtifact != null) ...[
                const SizedBox(width: 6),
                ShadButton.outline(
                  size: ShadButtonSize.sm,
                  onPressed: () => onRevealArtifact!(primary.path),
                  child: const Text('打开目录'),
                ),
              ],
            ],
          ),
        ],
      );
    }

    // Single generated image: adaptive aspect-preserving preview card with actions
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => _openPreviewDialog(context, primary),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280, maxWidth: 420),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.file(
                  File(primary.path),
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => _MissingImagePlaceholder(
                    width: 220,
                    height: 140,
                    path: primary.path,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              titleText,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.foreground,
              ),
            ),
            Text(
              primary.model != null && primary.model!.isNotEmpty
                  ? '${primary.model} · $metaLabel'
                  : metaLabel,
              style: TextStyle(
                fontSize: 11,
                fontFamily: 'SF Mono',
                fontFamilyFallback: agUiMonoFonts,
                color: theme.colorScheme.mutedForeground,
              ),
            ),
            ShadButton.outline(
              size: ShadButtonSize.sm,
              onPressed: () => _openPreviewDialog(context, primary),
              child: const Text('放大检视'),
            ),
            ShadButton.outline(
              size: ShadButtonSize.sm,
              onPressed: () => _saveImage(context, primary),
              child: const Text('另存为'),
            ),
            if (onRevealArtifact != null)
              ShadButton.outline(
                size: ShadButtonSize.sm,
                onPressed: () => onRevealArtifact!(primary.path),
                child: const Text('打开目录'),
              ),
          ],
        ),
      ],
    );
  }

  void _openPreviewDialog(BuildContext context, ToolImageItem img) {
    final label = img.sizeLabel.isNotEmpty ? img.sizeLabel : fallbackMetaLabel;
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920, maxHeight: 720),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        img.model != null && img.model!.isNotEmpty
                            ? '${img.model} · $label'
                            : label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    ShadButton.outline(
                      size: ShadButtonSize.sm,
                      onPressed: () => _saveImage(ctx, img),
                      child: const Text('另存为'),
                    ),
                    if (onRevealArtifact != null) ...[
                      const SizedBox(width: 8),
                      ShadButton.outline(
                        size: ShadButtonSize.sm,
                        onPressed: () => onRevealArtifact!(img.path),
                        child: const Text('打开目录'),
                      ),
                    ],
                    const SizedBox(width: 4),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: InteractiveViewer(
                    child: Image.file(
                      File(img.path),
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => _MissingImagePlaceholder(
                        width: 320,
                        height: 200,
                        path: img.path,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MissingImagePlaceholder extends StatelessWidget {
  final double width;
  final double height;
  final String path;

  const _MissingImagePlaceholder({
    required this.width,
    required this.height,
    required this.path,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Container(
      width: width,
      height: height,
      padding: const EdgeInsets.all(10),
      color: theme.colorScheme.muted,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.broken_image_outlined,
            size: 22,
            color: theme.colorScheme.mutedForeground,
          ),
          const SizedBox(height: 6),
          Text(
            '图片文件不存在或已移动',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10.5,
              color: theme.colorScheme.mutedForeground,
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
    final theme = ShadTheme.of(context);
    final isViolation = alert.kind == SecurityAlertKind.policyViolation;
    final accent =
        isViolation ? theme.colorScheme.destructive : Colors.amber.shade800;
    final bg = isViolation
        ? theme.colorScheme.destructive.withValues(alpha: 0.1)
        : Colors.amber.withValues(alpha: 0.12);
    final border = accent.withValues(alpha: 0.35);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isViolation ? Icons.lock_outline_rounded : Icons.shield_outlined,
            size: 16,
            color: accent,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        alert.title,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                      ),
                    ),
                    if (alert.ruleTag != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          alert.ruleTag!,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontFamily: 'SF Mono',
                            fontFamilyFallback: agUiMonoFonts,
                            color: accent,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  alert.detail,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.4,
                    color: theme.colorScheme.foreground.withValues(alpha: 0.88),
                  ),
                ),
              ],
            ),
          ),
        ],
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
          Row(
            children: [
              Text(
                '状态增量更新',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.foreground,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: theme.colorScheme.muted,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'STATE_DELTA',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontFamily: 'SF Mono',
                    fontFamilyFallback: agUiMonoFonts,
                    color: muted,
                  ),
                ),
              ),
              const Spacer(),
              if (delta.rev != null)
                Text(
                  'rev #${delta.rev}',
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
    final theme = ShadTheme.of(context);
    final danger = theme.colorScheme.destructive;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: danger.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: danger.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(Icons.warning_amber_rounded, size: 18, color: danger),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      item.recoverable ? '可恢复异常 (RUN_ERROR)' : '运行失败 · $timeLabel',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: danger,
                      ),
                    ),
                    if (item.code != null && item.code!.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.card.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          item.code!,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontFamily: 'SF Mono',
                            fontFamilyFallback: agUiMonoFonts,
                            color: danger,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  item.retryCount != null
                      ? '${item.error}（第 ${item.retryCount} 次自动重试）'
                      : item.error,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: danger.withValues(alpha: 0.9),
                  ),
                ),
              ],
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(width: 10),
            ShadButton.outline(
              size: ShadButtonSize.sm,
              onPressed: onRetry,
              child: Text(
                '重试',
                style: TextStyle(color: danger, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ],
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
    final muted = theme.colorScheme.mutedForeground;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(child: Divider(height: 1, color: theme.colorScheme.border)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: theme.colorScheme.muted.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: theme.colorScheme.border),
              ),
              child: Text(
                '✦ 此会话已切换模型至 $modelLabel',
                style: TextStyle(
                  fontSize: 10.5,
                  fontFamily: 'SF Mono',
                  fontFamilyFallback: agUiMonoFonts,
                  color: muted,
                ),
              ),
            ),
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
    final accent = Colors.orange.shade800;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.32)),
      ),
      child: Row(
        children: [
          Icon(Icons.pause_circle_outline_rounded, size: 17, color: accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '流式生成已暂停 · 已保留当前上下文',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: accent,
              ),
            ),
          ),
          if (onResume != null)
            ShadButton(
              size: ShadButtonSize.sm,
              onPressed: onResume,
              child: const Text('继续生成'),
            ),
        ],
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

  const AgUiCompletedFooter({
    super.key,
    required this.timeLabel,
    this.durationMs,
    this.toolCount = 0,
    this.copyText,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final primary = theme.colorScheme.primary;
    final muted = theme.colorScheme.mutedForeground;
    final dur = formatAgUiDuration(durationMs);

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
                '已完成',
                timeLabel,
                if (dur.isNotEmpty) dur,
                if (toolCount > 0) '$toolCount 步工具',
              ].join(' · '),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: muted,
              ),
            ),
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
                        '复制',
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
                'A2UI 校验降级：已拒绝未注册组件 "${card.component}" (${card.errorMessage ?? 'UI_COMPONENT_NOT_ALLOWED'})',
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
                    'A2UI 受控组件 · ${card.component}',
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
                  ? '已通过白名单校验，等待交互输入'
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
