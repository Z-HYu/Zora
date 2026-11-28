/// Run 事件时间线视图（纯渲染 + 入场动画）。
///
/// # 本文件包含
/// - 监听 [RunViewModel]，经 [buildTimelineItems] 重排后渲染
/// - 顺序：用户 → 已开始 → 过程卡 → 助手 → 完成
/// - 新消息/过程块的 slide + fade 入场；思考中三点跳动
///
/// # 不包含
/// - Event 归约（[EventReducer]）；WebSocket 订阅（[RunViewModel]）
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_smooth_markdown/flutter_smooth_markdown.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../agent_client/event_reducer.dart';
import '../run_view_model.dart';
import 'timeline_builder.dart';

const _sansFallbackFonts = [
  '-apple-system',
  'BlinkMacSystemFont',
  'PingFang SC',
  'Segoe UI',
  'Microsoft YaHei',
  'Roboto',
  'Noto Sans CJK SC',
  'sans-serif',
];

const _monoFallbackFonts = [
  'SF Mono',
  'Menlo',
  'Monaco',
  'Consolas',
  'JetBrains Mono',
  'Courier New',
  'monospace',
];

/// Renders an animated run timeline from [RunViewModel].
class RunTimeline extends StatefulWidget {
  final String? filterRunId;
  final RunViewModel viewModel;
  final VoidCallback? onCompleted;

  const RunTimeline({
    super.key,
    required this.viewModel,
    this.filterRunId,
    this.onCompleted,
  });

  @override
  State<RunTimeline> createState() => _RunTimelineState();
}

class _RunTimelineState extends State<RunTimeline> {
  final ScrollController _scrollController = ScrollController();
  int _lastEventCount = 0;
  bool _wasTerminal = false;
  bool? _processExpandedOverride;

  /// Item keys that have already played enter animation.
  final Set<String> _animatedKeys = {};

  @override
  void initState() {
    super.initState();
    widget.viewModel.addListener(_onVmChanged);
    // Defer load: selectRun may already have prepared the timeline; avoid
    // notifying parents while this element is still mounting.
    final runId = widget.filterRunId;
    if (runId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        widget.viewModel.loadTimeline(runId);
      });
    }
  }

  @override
  void didUpdateWidget(covariant RunTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewModel != widget.viewModel) {
      oldWidget.viewModel.removeListener(_onVmChanged);
      widget.viewModel.addListener(_onVmChanged);
    }
    if (oldWidget.filterRunId != widget.filterRunId &&
        widget.filterRunId != null) {
      _lastEventCount = 0;
      _wasTerminal = false;
      _processExpandedOverride = null;
      _animatedKeys.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        widget.viewModel.loadTimeline(widget.filterRunId!);
      });
    }
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_onVmChanged);
    _scrollController.dispose();
    super.dispose();
  }

  void _onVmChanged() {
    if (!mounted) return;
    final runId = widget.filterRunId;
    if (runId == null) {
      setState(() {});
      return;
    }

    final state = widget.viewModel.timelineFor(runId);
    final count = state.events.length;

    var isAtBottom = true;
    if (_scrollController.hasClients) {
      final pos = _scrollController.position;
      isAtBottom = pos.pixels >= pos.maxScrollExtent - 48.0;
    }

    final grew = count > _lastEventCount;
    // Only the newly arrived slice matters — history still in the buffer must
    // not suppress enter animations for subsequent live turns.
    final newSlice =
        grew ? state.events.sublist(_lastEventCount) : state.events.sublist(0, 0);
    final batchIsReplay =
        newSlice.isNotEmpty && newSlice.every((e) => e.isReplay);

    // Replay batch: mark items as already animated (no cascade flash on load).
    // Live batches leave keys unset so new bubbles/process cards can enter.
    if (batchIsReplay) {
      final items = buildTimelineItems(state);
      for (final it in items) {
        _animatedKeys.add(_stableItemKey(it));
      }
    }

    setState(() => _lastEventCount = count);

    if (grew && isAtBottom) {
      if (batchIsReplay) {
        _scrollToBottomInstant();
      } else {
        _scrollToBottom();
      }
    }

    if (state.isTerminal && !_wasTerminal) {
      _wasTerminal = true;
      widget.onCompleted?.call();
    } else if (!state.isTerminal) {
      _wasTerminal = false;
    }
  }

  RunTimelineState get _state {
    final runId = widget.filterRunId;
    if (runId == null) return const RunTimelineState();
    return widget.viewModel.timelineFor(runId);
  }

  /// Identity for enter animation / list keys.
  /// Process cards use [TimelineProcess.turnKey] so step updates stay stable
  /// while each turn still animates independently.
  String _stableItemKey(TimelineItem item) {
    return switch (item) {
      TimelineUserMessage(:final messageId) => 'user_$messageId',
      TimelineAssistantMessage(:final messageId) => 'asst_$messageId',
      TimelineMetaStarted(:final createdAt) => 'start_$createdAt',
      TimelineMetaCompleted(:final createdAt) => 'done_$createdAt',
      TimelineMetaFailed(:final createdAt) => 'fail_$createdAt',
      TimelineProcess(:final turnKey) => 'process_$turnKey',
      TimelineReasoning(:final messageId) => 'reason_$messageId',
    };
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _scrollToBottomInstant() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  String _formatClock(int ms) {
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  String _formatDuration(int? ms) {
    if (ms == null || ms < 0) return '';
    if (ms < 1000) return '${ms}ms';
    final sec = ms / 1000;
    if (sec < 60) return '${sec.toStringAsFixed(1)}s';
    final m = sec ~/ 60;
    final s = (sec % 60).round();
    return '${m}m ${s}s';
  }

  bool _shouldAnimate(String key) {
    if (_animatedKeys.contains(key)) return false;
    _animatedKeys.add(key);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final state = _state;
    final items = buildTimelineItems(state);

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      switchInCurve: Curves.easeOutCubic,
      child: state.events.isEmpty
          ? _EmptyConnecting(key: const ValueKey('empty'))
          : KeyedSubtree(
              key: const ValueKey('list'),
              child: RawScrollbar(
                controller: _scrollController,
                thumbColor: theme.colorScheme.mutedForeground.withValues(
                  alpha: Theme.of(context).brightness == Brightness.dark
                      ? 0.4
                      : 0.55,
                ),
                thickness: 5,
                radius: const Radius.circular(3),
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context)
                      .copyWith(scrollbars: false),
                  child: ListView.builder(
                    controller: _scrollController,
                    physics: const BouncingScrollPhysics(
                      parent: AlwaysScrollableScrollPhysics(),
                    ),
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      return _buildItem(items[index], index);
                    },
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildItem(TimelineItem item, int index) {
    final key = _stableItemKey(item);
    final animate = _shouldAnimate(key);

    final Offset slideBegin = switch (item) {
      TimelineUserMessage() => const Offset(0.08, 0.12),
      TimelineAssistantMessage() => const Offset(-0.06, 0.1),
      TimelineProcess() => const Offset(0, 0.08),
      TimelineReasoning() => const Offset(0, 0.06),
      _ => const Offset(0, 0.06),
    };

    final child = switch (item) {
      TimelineUserMessage(:final text, :final createdAt) => _UserBubble(
          text: text,
          timeLabel: _formatClock(createdAt),
        ),
      TimelineAssistantMessage(:final text, :final streaming) =>
        _AssistantBubble(text: text, streaming: streaming),
      TimelineMetaStarted(:final createdAt, :final live) => _MetaLine(
          icon: Icons.play_arrow_rounded,
          text: '已开始 · ${_formatClock(createdAt)}',
          color: live
              ? ShadTheme.of(context).colorScheme.primary
              : ShadTheme.of(context).colorScheme.mutedForeground,
          live: live,
        ),
      TimelineMetaCompleted(:final createdAt, :final durationMs) => _MetaLine(
          icon: Icons.check_circle_rounded,
          text: durationMs != null
              ? '已完成 · ${_formatClock(createdAt)} · ${_formatDuration(durationMs)}'
              : '已完成 · ${_formatClock(createdAt)}',
          color: ShadTheme.of(context).colorScheme.primary,
        ),
      TimelineMetaFailed(:final createdAt, :final error) => _MetaLine(
          icon: Icons.error_rounded,
          text: '失败 · ${_formatClock(createdAt)} · $error',
          color: ShadTheme.of(context).colorScheme.destructive,
        ),
      TimelineProcess(
        :final steps,
        :final isRunning,
        :final forceExpand,
      ) =>
        _ProcessCard(
          steps: steps,
          isRunning: isRunning,
          expanded: _processExpandedOverride ?? forceExpand || isRunning,
          onToggleExpand: () {
            setState(() {
              final current =
                  _processExpandedOverride ?? forceExpand || isRunning;
              _processExpandedOverride = !current;
            });
          },
          onResolveApproval: (id, decision) {
            widget.viewModel.resolveApproval(id, decision);
          },
        ),
      TimelineReasoning(:final text, :final streaming) => _ReasoningCard(
          text: text,
          streaming: streaming,
        ),
    };

    return _Appear(
      key: ValueKey(key),
      animate: animate,
      slideBegin: slideBegin,
      delay: Duration(milliseconds: animate ? math.min(index * 30, 120) : 0),
      child: child,
    );
  }
}

// ─── Empty / Appear ────────────────────────────────────────────────

class _EmptyConnecting extends StatelessWidget {
  const _EmptyConnecting({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const _PulsingDots(),
          const SizedBox(height: 16),
          Text(
            '等待运行事件…',
            style: TextStyle(
              color: theme.colorScheme.mutedForeground,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

/// Slide-up + fade enter animation for timeline rows.
class _Appear extends StatefulWidget {
  final Widget child;
  final bool animate;
  final Offset slideBegin;
  final Duration delay;

  const _Appear({
    super.key,
    required this.child,
    required this.animate,
    required this.slideBegin,
    this.delay = Duration.zero,
  });

  @override
  State<_Appear> createState() => _AppearState();
}

class _AppearState extends State<_Appear> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;
  late final Animation<double> _scale;
  Timer? _delayTimer;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    final curve = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    _fade = curve;
    _slide = Tween<Offset>(begin: widget.slideBegin, end: Offset.zero)
        .animate(curve);
    _scale = Tween<double>(begin: 0.96, end: 1).animate(curve);

    if (widget.animate) {
      if (widget.delay == Duration.zero) {
        _c.forward();
      } else {
        _delayTimer = Timer(widget.delay, () {
          if (mounted) _c.forward();
        });
      }
    } else {
      _c.value = 1;
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(
        position: _slide,
        child: ScaleTransition(
          scale: _scale,
          alignment: Alignment.bottomCenter,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Three bouncing dots for “thinking / connecting”.
///
/// [size] is each dot diameter; total width ≈ 3*size + 4*gap.
class _PulsingDots extends StatefulWidget {
  final double size;
  final double gap;
  final double bounce;

  const _PulsingDots({
    this.size = 5,
    this.gap = 2,
    this.bounce = 2,
  });

  @override
  State<_PulsingDots> createState() => _PulsingDotsState();
}

class _PulsingDotsState extends State<_PulsingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = ShadTheme.of(context).colorScheme.primary;
    final size = widget.size;
    final gap = widget.gap;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final t = (_c.value + i * 0.2) % 1.0;
            final y = math.sin(t * math.pi * 2) * widget.bounce;
            final opacity =
                0.35 + 0.65 * (0.5 + 0.5 * math.sin(t * math.pi * 2));
            return Padding(
              padding: EdgeInsets.only(
                left: i == 0 ? 0 : gap,
                right: i == 2 ? 0 : gap,
              ),
              child: Transform.translate(
                offset: Offset(0, -y),
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: opacity),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

// ─── Message bubbles ───────────────────────────────────────────────

/// Collapsible reasoning summary from real `reasoning.*` events.
class _ReasoningCard extends StatefulWidget {
  final String text;
  final bool streaming;

  const _ReasoningCard({required this.text, required this.streaming});

  @override
  State<_ReasoningCard> createState() => _ReasoningCardState();
}

class _ReasoningCardState extends State<_ReasoningCard> {
  bool? _expandedOverride;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final muted = theme.colorScheme.mutedForeground;
    // Default expanded so reasoning summary is visible; user can collapse.
    final isExpanded = _expandedOverride ?? true;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.muted.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: widget.streaming
              ? theme.colorScheme.primary.withValues(alpha: 0.28)
              : theme.colorScheme.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                setState(() {
                  _expandedOverride = !isExpanded;
                });
              },
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    Icon(
                      Icons.psychology_outlined,
                      size: 15,
                      color: widget.streaming
                          ? theme.colorScheme.primary
                          : muted,
                    ),
                    const SizedBox(width: 8),
                    if (widget.streaming) ...[
                      const _PulsingDots(size: 4, gap: 1.5, bounce: 1.5),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text(
                        widget.streaming ? '思考中…' : '思考',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.foreground,
                        ),
                      ),
                    ),
                    AnimatedRotation(
                      turns: isExpanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(
                        Icons.keyboard_arrow_down,
                        size: 18,
                        color: muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox(width: double.infinity),
            secondChild: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Text(
                widget.text,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.45,
                  color: muted,
                ),
              ),
            ),
            crossFadeState: isExpanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 200),
            sizeCurve: Curves.easeOutCubic,
          ),
        ],
      ),
    );
  }
}

class _MetaLine extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  final bool live;

  const _MetaLine({
    required this.icon,
    required this.text,
    required this.color,
    this.live = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          if (live)
            _LivePlayBadge(color: color)
          else
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 12, color: color),
            ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11.5,
                color: color,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Soft dual-ring pulse + play glyph — used while the turn is still live.
class _LivePlayBadge extends StatefulWidget {
  final Color color;
  const _LivePlayBadge({required this.color});

  @override
  State<_LivePlayBadge> createState() => _LivePlayBadgeState();
}

class _LivePlayBadgeState extends State<_LivePlayBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color;
    return SizedBox(
      width: 22,
      height: 22,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          final outerScale = 0.55 + t * 0.55;
          final outerOpacity = (1.0 - t) * 0.45;
          final innerT = (t + 0.45) % 1.0;
          final innerScale = 0.55 + innerT * 0.45;
          final innerOpacity = (1.0 - innerT) * 0.28;
          final corePulse = 0.92 + 0.08 * math.sin(t * math.pi * 2);

          return Stack(
            alignment: Alignment.center,
            children: [
              Transform.scale(
                scale: outerScale,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: color.withValues(alpha: outerOpacity),
                      width: 1.2,
                    ),
                  ),
                ),
              ),
              Transform.scale(
                scale: innerScale,
                child: Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: color.withValues(alpha: innerOpacity),
                      width: 1,
                    ),
                  ),
                ),
              ),
              Transform.scale(
                scale: corePulse,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color.withValues(alpha: 0.14),
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.22 * (1 - t * 0.5)),
                        blurRadius: 6,
                        spreadRadius: 0.5,
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.play_arrow_rounded,
                    size: 13,
                    color: color,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _UserBubble extends StatelessWidget {
  final String text;
  final String timeLabel;

  const _UserBubble({required this.text, required this.timeLabel});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final primary = theme.colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    primary.withValues(alpha: 0.16),
                    primary.withValues(alpha: 0.08),
                  ],
                ),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(18),
                  topRight: Radius.circular(18),
                  bottomLeft: Radius.circular(18),
                  bottomRight: Radius.circular(6),
                ),
                border: Border.all(color: primary.withValues(alpha: 0.18)),
                boxShadow: [
                  BoxShadow(
                    color: primary.withValues(alpha: 0.06),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  child: Text(
                    text,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.45,
                      color: theme.colorScheme.foreground,
                      fontFamilyFallback: _sansFallbackFonts,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            timeLabel,
            style: TextStyle(
              fontSize: 10,
              color: theme.colorScheme.mutedForeground,
            ),
          ),
        ],
      ),
    );
  }
}

class _AssistantBubble extends StatelessWidget {
  final String text;
  final bool streaming;

  const _AssistantBubble({required this.text, this.streaming = false});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final bubbleTextColor = theme.colorScheme.foreground;

    return Align(
      alignment: Alignment.centerLeft,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        margin: const EdgeInsets.symmetric(vertical: 8),
        constraints: const BoxConstraints(maxWidth: 600),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: theme.colorScheme.card,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(6),
            topRight: Radius.circular(18),
            bottomLeft: Radius.circular(18),
            bottomRight: Radius.circular(18),
          ),
          border: Border.all(color: theme.colorScheme.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (streaming)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const _PulsingDots(),
                    const SizedBox(width: 8),
                    Text(
                      '生成中',
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
            AnimatedSize(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topLeft,
              child: SmoothMarkdown(
                data: text,
                selectable: true,
                useEnhancedComponents: true,
                styleSheet:
                    MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
                  paragraphStyle: TextStyle(
                    color: bubbleTextColor,
                    fontSize: 14,
                    height: 1.5,
                    fontFamilyFallback: _sansFallbackFonts,
                  ),
                  listBulletStyle:
                      TextStyle(color: bubbleTextColor, fontSize: 13.5),
                  inlineCodeStyle: TextStyle(
                    color: theme.colorScheme.primary,
                    backgroundColor: theme.colorScheme.muted,
                    fontFamily: 'SF Mono',
                    fontFamilyFallback: _monoFallbackFonts,
                    fontSize: 12,
                  ),
                  codeBlockStyle: TextStyle(
                    color: theme.colorScheme.foreground,
                    fontFamily: 'SF Mono',
                    fontFamilyFallback: _monoFallbackFonts,
                    fontSize: 11.5,
                    height: 1.4,
                  ),
                  codeBlockPadding: const EdgeInsets.all(12),
                  codeBlockDecoration: BoxDecoration(
                    color: theme.colorScheme.muted,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: theme.colorScheme.border),
                  ),
                  h1Style: TextStyle(
                    color: bubbleTextColor,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    fontFamilyFallback: _sansFallbackFonts,
                  ),
                  h2Style: TextStyle(
                    color: bubbleTextColor,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    fontFamilyFallback: _sansFallbackFonts,
                  ),
                  h3Style: TextStyle(
                    color: bubbleTextColor,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    fontFamilyFallback: _sansFallbackFonts,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Process card ──────────────────────────────────────────────────

class _ProcessCard extends StatelessWidget {
  final List<ProcessStep> steps;
  final bool isRunning;
  final bool expanded;
  final VoidCallback onToggleExpand;
  final void Function(String approvalId, String decision) onResolveApproval;

  const _ProcessCard({
    required this.steps,
    required this.isRunning,
    required this.expanded,
    required this.onToggleExpand,
    required this.onResolveApproval,
  });

  String get _headerLabel {
    if (steps.any((s) => s.status == ProcessStepStatus.waiting)) {
      return '等待审批';
    }
    if (isRunning) {
      final running =
          steps.where((s) => s.status == ProcessStepStatus.running);
      if (running.isNotEmpty) return running.last.title;
      return '处理中…';
    }
    return '过程 · ${steps.length} 步';
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final border = theme.colorScheme.border;
    final muted = theme.colorScheme.mutedForeground;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      margin: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.muted.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isRunning
              ? theme.colorScheme.primary.withValues(alpha: 0.35)
              : border,
        ),
        boxShadow: isRunning
            ? [
                BoxShadow(
                  color: theme.colorScheme.primary.withValues(alpha: 0.08),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onToggleExpand,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(14)),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                child: Row(
                  children: [
                    if (isRunning)
                      const _PulsingDots(size: 4, gap: 1.5, bounce: 1.5)
                    else
                      Icon(Icons.account_tree_outlined, size: 15, color: muted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: Text(
                          _headerLabel,
                          key: ValueKey(_headerLabel),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.foreground,
                          ),
                        ),
                      ),
                    ),
                    AnimatedRotation(
                      turns: expanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 220),
                      child: Icon(
                        Icons.keyboard_arrow_down,
                        size: 20,
                        color: muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox(width: double.infinity),
            secondChild: Column(
              children: [
                Divider(height: 1, color: border),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Column(
                    children: [
                      for (var i = 0; i < steps.length; i++) ...[
                        if (i > 0) const SizedBox(height: 10),
                        _ProcessStepRow(
                          step: steps[i],
                          onResolveApproval: onResolveApproval,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            crossFadeState: expanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 240),
            sizeCurve: Curves.easeOutCubic,
          ),
        ],
      ),
    );
  }
}

class _ProcessStepRow extends StatelessWidget {
  final ProcessStep step;
  final void Function(String approvalId, String decision) onResolveApproval;

  const _ProcessStepRow({
    required this.step,
    required this.onResolveApproval,
  });

  IconData get _icon {
    switch (step.kind) {
      case ProcessStepKind.skill:
        return Icons.auto_awesome_outlined;
      case ProcessStepKind.tool:
        return Icons.build_circle_outlined;
      case ProcessStepKind.approval:
        return Icons.gavel_outlined;
    }
  }

  Color _statusColor(ShadThemeData theme) {
    switch (step.status) {
      case ProcessStepStatus.running:
      case ProcessStepStatus.pending:
        return theme.colorScheme.primary;
      case ProcessStepStatus.done:
        return const Color(0xFF10B981);
      case ProcessStepStatus.failed:
      case ProcessStepStatus.denied:
        return theme.colorScheme.destructive;
      case ProcessStepStatus.waiting:
        return Colors.amber.shade700;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final color = _statusColor(theme);

    if (step.kind == ProcessStepKind.approval &&
        step.status == ProcessStepStatus.waiting &&
        step.approvalId != null) {
      return _ApprovalInline(
        approvalId: step.approvalId!,
        summary: step.approvalSummary ?? step.detail ?? '需要审批',
        command: step.approvalCommand ?? '',
        onResolve: onResolveApproval,
      );
    }

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) {
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 6 * (1 - t)),
            child: child,
          ),
        );
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: step.status == ProcessStepStatus.running
                ? SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.5,
                      color: color,
                    ),
                  )
                : Icon(_icon, size: 14, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  step.title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: theme.colorScheme.foreground,
                  ),
                ),
                if (step.detail != null && step.detail!.trim().isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    step.detail!,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.35,
                      color: theme.colorScheme.mutedForeground,
                      fontFamily: step.kind == ProcessStepKind.tool
                          ? 'SF Mono'
                          : null,
                      fontFamilyFallback: step.kind == ProcessStepKind.tool
                          ? _monoFallbackFonts
                          : null,
                    ),
                  ),
                ],
                if (step.imagePath != null && step.imagePath!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(
                      File(step.imagePath!),
                      height: 160,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) {
                        return Text(
                          step.imagePath!,
                          style: TextStyle(
                            fontSize: 11,
                            color: theme.colorScheme.mutedForeground,
                          ),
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
    );
  }
}

class _ApprovalInline extends StatelessWidget {
  final String approvalId;
  final String summary;
  final String command;
  final void Function(String id, String decision) onResolve;

  const _ApprovalInline({
    required this.approvalId,
    required this.summary,
    required this.command,
    required this.onResolve,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final danger = theme.colorScheme.destructive;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: danger.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.warning_amber_rounded, size: 18, color: danger),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '需要你的批准',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: danger,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            summary,
            style: TextStyle(
              fontSize: 12,
              color: theme.colorScheme.foreground,
            ),
          ),
          if (command.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: theme.colorScheme.muted,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                command,
                style: TextStyle(
                  fontFamily: 'SF Mono',
                  fontFamilyFallback: _monoFallbackFonts,
                  fontSize: 11,
                  color: theme.colorScheme.foreground,
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              ShadButton.outline(
                size: ShadButtonSize.sm,
                onPressed: () => onResolve(approvalId, 'denied'),
                child: Text(
                  '拒绝',
                  style: TextStyle(
                    color: danger,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ShadButton(
                size: ShadButtonSize.sm,
                onPressed: () => onResolve(approvalId, 'approved'),
                child: const Text('批准'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
