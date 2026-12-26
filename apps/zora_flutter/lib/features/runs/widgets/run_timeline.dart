/// Run 事件时间线视图（纯渲染 + 入场动画，基于 Stitch AG-UI 扁平流式规范）。
///
/// # 本文件包含
/// - 监听 [RunViewModel]，经 [buildTimelineItems] 重排后渲染
/// - 委托 `agui_stream_widgets.dart` 渲染用户附件/远程气泡、扁平 Markdown 流、
///   左竖线推理流、多态工具卡片、4 态人工审批门禁、安全/策略告警、State Delta 与 A2UI 容器
///
/// # 不包含
/// - Event reduction and transport subscriptions belong to the Runs coordinator.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zora_flutter/ui/components/components.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../agent_client/event_reducer.dart';
import '../run_providers.dart';
import '../run_view_model.dart';
import 'agui_stream_widgets.dart';
import 'timeline_builder.dart';

/// Renders an animated run timeline from [RunViewModel].
class RunTimeline extends StatefulWidget {
  final String? filterThreadId;
  final RunViewModel viewModel;
  final VoidCallback? onCompleted;
  final bool _connected;

  const RunTimeline({
    super.key,
    required this.viewModel,
    this.filterThreadId,
    this.onCompleted,
  }) : _connected = false;

  /// Follow only this thread in the application container. Isolated previews
  /// may still supply a standalone adapter with the default constructor.
  const RunTimeline.connected({
    super.key,
    required this.viewModel,
    this.filterThreadId,
    this.onCompleted,
  }) : _connected = true;

  @override
  State<RunTimeline> createState() => _RunTimelineState();
}

class _RunTimelineState extends State<RunTimeline> {
  late final ScrollController _scrollController = ScrollController(
    onAttach: _showLatestOnAttach,
  );
  int _lastEventCount = 0;
  String? _completedRun;
  bool? _processExpandedOverride;

  /// Item keys that have already played enter animation.
  final Set<String> _animatedKeys = {};

  @override
  void initState() {
    super.initState();
    if (!widget._connected) widget.viewModel.addListener(_onVmChanged);
    _initializeTimeline();
  }

  @override
  void didUpdateWidget(covariant RunTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewModel != widget.viewModel ||
        oldWidget._connected != widget._connected) {
      if (!oldWidget._connected) {
        oldWidget.viewModel.removeListener(_onVmChanged);
      }
      if (!widget._connected) widget.viewModel.addListener(_onVmChanged);
    }
    if (oldWidget.filterThreadId != widget.filterThreadId ||
        oldWidget.viewModel != widget.viewModel) {
      _initializeTimeline();
      _processExpandedOverride = null;
      _animatedKeys.clear();
    }
  }

  @override
  void dispose() {
    if (!widget._connected) widget.viewModel.removeListener(_onVmChanged);
    _scrollController.dispose();
    super.dispose();
  }

  void _initializeTimeline() {
    _lastEventCount = _state.events.length;
    _completedRun = _state.isTerminal ? _state.displayRunId : null;
  }

  void _onVmChanged() {
    if (!mounted) return;
    _observe(_state);
    setState(() {});
  }

  void _observe(RunTimelineState state) {
    final count = state.events.length;

    final grew = count > _lastEventCount;
    final newSlice = grew
        ? state.events.sublist(_lastEventCount)
        : state.events.sublist(0, 0);
    final batchIsReplay =
        newSlice.isNotEmpty && newSlice.every((e) => e.isReplay);

    if (batchIsReplay) {
      final items = buildTimelineItems(state);
      for (final it in items) {
        _animatedKeys.add(_stableItemKey(it));
      }
    }

    _lastEventCount = count;
    final run = state.displayRunId;
    if (state.isTerminal && run != null && run != _completedRun) {
      _completedRun = run;
      widget.onCompleted?.call();
    }
  }

  RunTimelineState get _state {
    final threadId = widget.filterThreadId;
    if (threadId == null) return const RunTimelineState();
    return widget.viewModel.timelineFor(threadId);
  }

  String _stableItemKey(TimelineItem item) {
    return switch (item) {
      TimelineUserMessage(:final stableId) => 'user_$stableId',
      TimelineAssistantMessage(:final messageId) => 'asst_$messageId',
      TimelineMetaStarted(:final createdAt) => 'start_$createdAt',
      TimelineMetaCompleted(:final createdAt) => 'done_$createdAt',
      TimelineMetaCancelled(:final createdAt) => 'cancel_$createdAt',
      TimelineRunPaused(:final createdAt) => 'paused_$createdAt',
      TimelineModelChanged(:final eventId) => 'model_$eventId',
      TimelineMetaFailed(:final createdAt, :final error) =>
        'fail_${createdAt}_${error.hashCode}',
      TimelineStepPill(:final eventId) => 'step_$eventId',
      TimelineSecurityAlert(:final eventId) => 'sec_$eventId',
      TimelineStateDelta(:final eventId) => 'delta_$eventId',
      TimelineGenUiCard(:final eventId) => 'genui_$eventId',
      TimelineProcess(:final turnKey) => 'process_$turnKey',
      TimelineReasoning(:final messageId) => 'reason_$messageId',
    };
  }

  String _resolveModelLabel(String modelId) {
    for (final m in widget.viewModel.models) {
      if (m['id']?.toString() == modelId) {
        return m['name']?.toString() ?? modelId;
      }
    }
    return modelId;
  }

  // The first layout has no previous metrics for the scroll physics to compare.
  void _showLatestOnAttach(ScrollPosition position) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_scrollController.positions.contains(position) ||
          !position.hasContentDimensions ||
          position.isScrollingNotifier.value ||
          position.pixels != position.minScrollExtent ||
          position.extentAfter == 0) {
        return;
      }
      position.jumpTo(position.maxScrollExtent);
    });
  }

  String _formatClock(int ms) {
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  bool _shouldAnimate(String key) {
    if (_animatedKeys.contains(key)) return false;
    _animatedKeys.add(key);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.filterThreadId;
    if (!widget._connected || id == null) {
      return _buildTimeline(context, _state);
    }
    return Consumer(
      builder: (context, ref, _) {
        final timeline = threadTimelineProvider((
          scope: widget.viewModel.scope,
          threadId: id,
        ));
        ref.listen(timeline, (_, next) => _observe(next));
        ref.watch(
          runProjectionProvider.select(
            (s) => (
              s.models,
              s.connected,
              s.canSend,
              s.byThread[id]?.canRetry,
              s.byThread[id]?.hasOlder,
            ),
          ),
        );
        return _buildTimeline(context, ref.watch(timeline));
      },
    );
  }

  Widget _buildTimeline(BuildContext context, RunTimelineState state) {
    final theme = ShadTheme.of(context);
    final items = buildTimelineItems(state);
    final threadId = widget.filterThreadId;
    final retry = threadId != null && widget.viewModel.canRetrySync(threadId);
    final older =
        !retry &&
        threadId != null &&
        widget.viewModel.hasOlderMessages(threadId);

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      switchInCurve: Curves.easeOutCubic,
      child: state.events.isEmpty && state.pendingTurn == null && !retry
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
                    key: ValueKey(widget.filterThreadId),
                    controller: _scrollController,
                    physics: const _TimelineScrollPhysics(
                      parent: AlwaysScrollableScrollPhysics(),
                    ),
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
                    itemCount: items.length + (older || retry ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (retry && index == items.length) {
                        return Center(
                          child: TextButton(
                            onPressed: () =>
                                widget.viewModel.retrySync(threadId),
                            child: const Text('重试同步'),
                          ),
                        );
                      }
                      if (older && index == 0) {
                        return Center(
                          child: TextButton(
                            onPressed: () =>
                                widget.viewModel.loadOlderMessages(threadId),
                            child: const Text('加载更早的消息'),
                          ),
                        );
                      }
                      return _buildItem(items, older ? index - 1 : index);
                    },
                  ),
                ),
              ),
            ),
    );
  }

  String? _lastAssistantTextBefore(List<TimelineItem> items, int index) {
    for (var i = index - 1; i >= 0; i--) {
      final it = items[i];
      if (it is TimelineAssistantMessage) return it.text;
      if (it is TimelineUserMessage) break;
    }
    return null;
  }

  Widget _buildProcess(TimelineProcess process) {
    final details = <ProcessStep>[];
    final images = <ProcessStep>[];
    for (final step in process.steps) {
      // Image results belong to the conversation even after a turn completes.
      if (step.isImageGeneration) {
        // A cancelled or paused turn may have no tool.completed event.
        if (!step.isInFlight || process.isRunning) images.add(step);
      } else {
        details.add(step);
      }
    }
    final expanded =
        _processExpandedOverride ?? process.forceExpand || process.isRunning;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (details.isNotEmpty)
          _ProcessCard(
            steps: details,
            isRunning: process.isRunning,
            expanded: expanded,
            onToggleExpand: () =>
                setState(() => _processExpandedOverride = !expanded),
            connected: widget._connected,
            onResolveApproval: widget.viewModel.resolveApproval,
            onRevealArtifact: widget.viewModel.revealArtifact,
          ),
        for (final step in images)
          AgUiToolCallCard(
            key: ValueKey(step.id),
            step: step,
            onRevealArtifact: widget.viewModel.revealArtifact,
          ),
      ],
    );
  }

  VoidCallback? _retryAction(TimelineUserMessage? message) {
    final threadId = widget.filterThreadId;
    final vm = widget.viewModel;
    if (threadId == null ||
        message == null ||
        !vm.canRetryTurn(threadId, message)) {
      return null;
    }
    return () => vm.retryTurn(threadId, message);
  }

  Widget _userBubble(TimelineUserMessage item) {
    final bubble = AgUiUserBubble(
      text: item.text,
      timeLabel: _formatClock(item.createdAt),
      isRemote: item.isRemote,
      attachments: item.attachments,
    );
    final op = item.delivery;
    if (op == null || op.phase == OperationPhase.confirmedByEvent) {
      return bubble;
    }
    final colors = ShadTheme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        bubble,
        _MetaLine(
          icon: op.failed ? Icons.error_outline : Icons.schedule,
          color: op.failed ? colors.destructive : colors.mutedForeground,
          text:
              op.message ??
              (op.phase == OperationPhase.accepted ? '已接收，等待执行' : '正在发送'),
          onRetry: _retryAction(item),
        ),
      ],
    );
  }

  Widget _buildItem(List<TimelineItem> items, int index) {
    final item = items[index];
    final key = _stableItemKey(item);
    final animate = _shouldAnimate(key);
    final runId = widget.viewModel.confirmedActiveRunId;

    final Offset slideBegin = switch (item) {
      TimelineUserMessage() => const Offset(0.06, 0.1),
      TimelineAssistantMessage() => const Offset(-0.04, 0.08),
      _ => const Offset(0, 0.06),
    };

    final child = switch (item) {
      TimelineUserMessage() => _userBubble(item),
      TimelineAssistantMessage(:final text, :final streaming) =>
        AgUiFlatAssistantStream(text: text, streaming: streaming),
      TimelineMetaStarted(:final createdAt, :final live) => _MetaLine(
        icon: Icons.play_arrow_rounded,
        text: '已开始 · ${_formatClock(createdAt)}',
        color: live
            ? ShadTheme.of(context).colorScheme.primary
            : ShadTheme.of(context).colorScheme.mutedForeground,
        live: live,
      ),
      TimelineMetaCompleted(
        :final createdAt,
        :final durationMs,
        :final toolCount,
      ) =>
        AgUiCompletedFooter(
          timeLabel: _formatClock(createdAt),
          durationMs: durationMs,
          toolCount: toolCount,
          copyText: _lastAssistantTextBefore(items, index),
          onRetry: _retryAction(item.retryMessage),
        ),
      TimelineMetaCancelled(:final createdAt, :final interruptedReply) =>
        _MetaLine(
          icon: Icons.cancel_outlined,
          text:
              '${interruptedReply ? '回复已中断' : '任务已取消'} · ${_formatClock(createdAt)}',
          onRetry: _retryAction(item.retryMessage),
          color: ShadTheme.of(context).colorScheme.mutedForeground,
        ),
      TimelineRunPaused() => AgUiPausedBanner(
        onResume: runId != null
            ? () => widget.viewModel.resumeRun(runId)
            : null,
      ),
      TimelineModelChanged(:final modelId) => AgUiModelChangedDivider(
        modelLabel: _resolveModelLabel(modelId),
      ),
      TimelineMetaFailed() => AgUiErrorBanner(
        item: item,
        onRetry: _retryAction(item.retryMessage),
        timeLabel: _formatClock(item.createdAt),
      ),
      TimelineStepPill(:final stepName, :final summary) => AgUiStepPill(
        stepName: stepName,
        summary: summary,
      ),
      TimelineSecurityAlert() => AgUiSecurityBanner(alert: item),
      TimelineStateDelta() => AgUiStateDeltaCard(delta: item),
      TimelineGenUiCard() => AgUiGenUiCard(card: item),
      TimelineProcess() => _buildProcess(item),
      TimelineReasoning(
        :final text,
        :final streaming,
        :final durationMs,
        :final hasEncrypted,
      ) =>
        AgUiReasoningStream(
          text: text,
          streaming: streaming,
          durationMs: durationMs,
          hasEncrypted: hasEncrypted,
        ),
    };

    return _Appear(
      key: ValueKey(key),
      animate: animate,
      slideBegin: slideBegin,
      delay: Duration(milliseconds: animate ? math.min(index * 24, 100) : 0),
      child: child,
    );
  }
}

/// Follow actual layout changes, including the final frames of animated Markdown.
class _TimelineScrollPhysics extends BouncingScrollPhysics {
  const _TimelineScrollPhysics({super.parent});

  @override
  _TimelineScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _TimelineScrollPhysics(parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    // The old metrics can predate a wheel event. Compare the live offset with
    // the previous bottom so even a small upward scroll releases the timeline.
    if (!isScrolling &&
        newPosition.pixels >= oldPosition.maxScrollExtent &&
        newPosition.maxScrollExtent.isFinite) {
      return newPosition.maxScrollExtent;
    }
    return super.adjustPositionForNewDimensions(
      oldPosition: oldPosition,
      newPosition: newPosition,
      isScrolling: isScrolling,
      velocity: velocity,
    );
  }
}

// ─── Empty / Appear / Live Indicators ──────────────────────────────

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
  Timer? _delayTimer;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    );
    final curve = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    _fade = curve;
    _slide = Tween<Offset>(
      begin: widget.slideBegin,
      end: Offset.zero,
    ).animate(curve);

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
      child: SlideTransition(position: _slide, child: widget.child),
    );
  }
}

class _PulsingDots extends StatefulWidget {
  final double size;
  final double gap;
  final double bounce;

  const _PulsingDots({this.size = 5, this.gap = 2, this.bounce = 2});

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
                left: i == 0 ? 0 : widget.gap,
                right: i == 2 ? 0 : widget.gap,
              ),
              child: Transform.translate(
                offset: Offset(0, -y),
                child: Container(
                  width: widget.size,
                  height: widget.size,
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

class _MetaLine extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  final bool live;
  final VoidCallback? onRetry;

  const _MetaLine({
    required this.icon,
    required this.text,
    required this.color,
    this.onRetry,
    this.live = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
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
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11.5,
                color: color,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (onRetry != null) ZoraIconButton.retry(onPressed: onRetry),
        ],
      ),
    );
  }
}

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
              Container(
                width: 17,
                height: 17,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: 0.14),
                ),
                child: Icon(Icons.play_arrow_rounded, size: 12, color: color),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ─── Process Container (Skill Pills + AgUiToolCallCard + 4-State HITL Approval) ──

class _ProcessCard extends StatelessWidget {
  final List<ProcessStep> steps;
  final bool isRunning;
  final bool expanded;
  final bool connected;
  final VoidCallback onToggleExpand;
  final void Function(String approvalId, String decision) onResolveApproval;
  final void Function(String path)? onRevealArtifact;

  const _ProcessCard({
    required this.steps,
    required this.isRunning,
    required this.expanded,
    required this.onToggleExpand,
    required this.onResolveApproval,
    required this.connected,
    this.onRevealArtifact,
  });

  String get _headerLabel {
    if (steps.any((s) => s.status == ProcessStepStatus.waiting)) {
      return '等待审批';
    }
    if (isRunning) {
      final running = steps.where((s) => s.status == ProcessStepStatus.running);
      if (running.isNotEmpty) return running.last.title;
      return '执行过程…';
    }
    return '执行过程 · ${steps.length} 步';
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final border = theme.colorScheme.border;
    final muted = theme.colorScheme.mutedForeground;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.card.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isRunning
              ? theme.colorScheme.primary.withValues(alpha: 0.35)
              : border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: InkWell(
              onTap: onToggleExpand,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    if (isRunning)
                      const _PulsingDots(size: 4, gap: 1.5, bounce: 1.5)
                    else
                      Icon(Icons.account_tree_outlined, size: 15, color: muted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _headerLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.foreground,
                        ),
                      ),
                    ),
                    AnimatedRotation(
                      turns: expanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 19,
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
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < steps.length; i++) ...[
                        if (i > 0) const SizedBox(height: 8),
                        _buildStep(context, steps[i]),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            crossFadeState: expanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 220),
            sizeCurve: Curves.easeOutCubic,
          ),
        ],
      ),
    );
  }

  Widget _buildStep(BuildContext context, ProcessStep step) {
    switch (step.kind) {
      case ProcessStepKind.skill:
        return _SkillActivationChip(step: step);
      case ProcessStepKind.tool:
        return AgUiToolCallCard(step: step, onRevealArtifact: onRevealArtifact);
      case ProcessStepKind.approval:
        if (!connected || step.approvalId == null) {
          return _ApprovalStepCard(step: step, onResolve: onResolveApproval);
        }
        return Consumer(
          builder: (context, ref, _) {
            final busy = ref.watch(
              runProjectionProvider.select(
                (s) => s.isBusy('approval.resolve', step.approvalId!),
              ),
            );
            return _ApprovalStepCard(
              step: step,
              onResolve: busy ? null : onResolveApproval,
            );
          },
        );
    }
  }
}

class _SkillActivationChip extends StatelessWidget {
  final ProcessStep step;
  const _SkillActivationChip({required this.step});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        ZoraBadge(step.title, tone: ZoraTone.success),
        if (step.detail?.isNotEmpty == true) ZoraBadge(step.detail!),
      ],
    );
  }
}

/// 4 态 HITL 人工审批门禁组件（waiting / approved / denied / expired）。
class _ApprovalStepCard extends StatelessWidget {
  final ProcessStep step;
  final void Function(String approvalId, String decision)? onResolve;

  const _ApprovalStepCard({required this.step, required this.onResolve});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);

    // 1) 待审批挂起态：醒目琥珀色卡片 + 风险标 + 命令框 + 批准/拒绝按钮
    if (step.status == ProcessStepStatus.waiting && step.approvalId != null) {
      final warning = ZoraPalette.of(context).tone(ZoraTone.warning);
      final amber = warning.ink;
      final riskText = (step.riskLevel ?? 'high').toUpperCase();

      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: warning.fill.withValues(alpha: .6),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: amber.withValues(alpha: .25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.gavel_rounded, size: 16, color: amber),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '需要你的批准',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      color: amber,
                    ),
                  ),
                ),
                Flexible(
                  child: ZoraBadge(
                    step.isRemote ? '$riskText · 远程提权' : '$riskText RISK',
                    tone: step.isRemote || riskText == 'HIGH'
                        ? ZoraTone.danger
                        : ZoraTone.warning,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              step.approvalSummary ?? step.detail ?? 'Agent 请求执行敏感操作',
              style: TextStyle(
                fontSize: 12,
                color: theme.colorScheme.foreground,
              ),
            ),
            if (step.approvalCommand != null &&
                step.approvalCommand!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.card,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: amber.withValues(alpha: .25)),
                ),
                child: Text(
                  step.approvalCommand!,
                  style: TextStyle(
                    fontFamily: 'SF Mono',
                    fontFamilyFallback: agUiMonoFonts,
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
                ZoraButton(
                  variant: ZoraButtonVariant.danger,
                  small: true,
                  onPressed: onResolve == null
                      ? null
                      : () => onResolve!(step.approvalId!, 'denied'),
                  child: const Text('拒绝'),
                ),
                const SizedBox(width: 8),
                ZoraButton(
                  small: true,
                  onPressed: onResolve == null
                      ? null
                      : () => onResolve!(step.approvalId!, 'approved'),
                  child: const Text('批准执行'),
                ),
              ],
            ),
          ],
        ),
      );
    }

    // 2) 历史收敛态：已批准 / 已拒绝 / 超时失效
    final (IconData icon, Color color, String badge) = switch (step.status) {
      ProcessStepStatus.done => (
        Icons.check_circle_outline_rounded,
        const Color(0xFF047857),
        'approved',
      ),
      ProcessStepStatus.denied => (
        Icons.cancel_outlined,
        theme.colorScheme.destructive,
        'denied',
      ),
      ProcessStepStatus.expired => (
        Icons.timer_off_outlined,
        theme.colorScheme.mutedForeground,
        'expired',
      ),
      _ => (
        Icons.gavel_outlined,
        theme.colorScheme.mutedForeground,
        step.status.name,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              step.detail != null && step.detail!.isNotEmpty
                  ? '${step.title} · ${step.detail}'
                  : step.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: color,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            badge,
            style: TextStyle(
              fontSize: 10,
              fontFamily: 'SF Mono',
              fontFamilyFallback: agUiMonoFonts,
              color: color.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}
