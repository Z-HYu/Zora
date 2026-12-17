/// 右侧 Agent 链路追踪检查器（Run Trace Inspector）。
///
/// 适配 280px 宽度，实时展示当前 Run 的：
/// - `trace_id` 标识与一键导出/复制 JSON
/// - 核心指标概览（总耗时 / 首字延迟 TTFT / 模型与工具次数 / 事件数）
/// - 父子层级 Span 瀑布图（点击任意节点展开 payload 元数据）
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../agent_client/event_reducer.dart';
import '../../../ui/widgets/app_toast.dart';
import '../../../ui/widgets/zora_icon_button.dart';
import 'agui_stream_widgets.dart';
import 'trace_builder.dart';

class RunTraceInspector extends StatefulWidget {
  final String? runId;
  final RunTimelineState? timelineState;
  final VoidCallback onClose;
  final Widget? panelTitle;

  const RunTraceInspector({
    super.key,
    required this.runId,
    required this.timelineState,
    required this.onClose,
    this.panelTitle,
  });

  @override
  State<RunTraceInspector> createState() => _RunTraceInspectorState();
}

class _RunTraceInspectorState extends State<RunTraceInspector> {
  // The sidebar unmounts inactive panels. Use a separate key from its scroll offset.
  Object get _spanKey => (RunTraceInspector, widget.runId);
  late String? _expandedSpanId = PageStorage.maybeOf(context)
      ?.readState(context, identifier: _spanKey) as String?;

  void _copyJson(BuildContext context, Object data, String label) {
    final text = const JsonEncoder.withIndent('  ').convert(data);
    Clipboard.setData(ClipboardData(text: text));
    AppToast.success(context, '已复制 $label');
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final summary = widget.timelineState != null
        ? buildRunTrace(widget.timelineState!)
        : const RunTraceSummary(
            traceId: null,
            totalDurationMs: null,
            ttftMs: null,
            modelCalls: 0,
            toolCalls: 0,
            eventCount: 0,
            windowStartAt: 0,
            windowEndAt: 0,
            spans: [],
          );

    return Container(
      color: theme.colorScheme.card,
      child: Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
            child: Row(
              children: [
                Icon(
                  Icons.account_tree_outlined,
                  color: theme.colorScheme.primary,
                  size: 15,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: widget.panelTitle ?? Text(
                    '链路追踪',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.foreground,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (summary.traceId != null)
                  Container(
                    margin: const EdgeInsets.only(right: 4),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      summary.traceId!.length > 12
                          ? summary.traceId!.substring(0, 12)
                          : summary.traceId!,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontFamily: 'SF Mono',
                        fontFamilyFallback: agUiMonoFonts,
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                if (!summary.isEmpty)
                  ZoraIconButton(
                    icon: Icons.copy_rounded,
                    size: 26,
                    iconSize: 13,
                    tooltip: '复制完整 Trace JSON',
                    onPressed: () => _copyJson(
                      context,
                      {
                        'run_id': widget.runId,
                        'trace_id': summary.traceId,
                        'total_duration_ms': summary.totalDurationMs,
                        'ttft_ms': summary.ttftMs,
                        'spans': summary.spans
                            .map(
                              (s) => {
                                'id': s.id,
                                'parent_id': s.parentId,
                                'kind': s.kind.name,
                                'name': s.name,
                                'status': s.status.name,
                                'start_at': s.startAt,
                                'end_at': s.endAt,
                                'duration_ms': s.durationMs,
                                if (s.ttftMs != null) 'ttft_ms': s.ttftMs,
                                'payload': s.payload,
                              },
                            )
                            .toList(),
                      },
                      'Trace JSON',
                    ),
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
          ),
          const Divider(height: 1),
          Expanded(
            child: summary.isEmpty
                ? _buildEmptyState(theme)
                : ListView(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
                    children: [
                      _buildMetricGrid(theme, summary),
                      const SizedBox(height: 14),
                      Text(
                        'SPAN 瀑布流 (${summary.spans.length})',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                          color: theme.colorScheme.mutedForeground,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final span in summary.spans)
                        _SpanRow(
                          span: span,
                          windowStartAt: summary.windowStartAt,
                          windowEndAt: summary.windowEndAt,
                          expanded: _expandedSpanId == span.id,
                          onToggle: () {
                            setState(() {
                              _expandedSpanId =
                                  _expandedSpanId == span.id ? null : span.id;
                              PageStorage.maybeOf(context)?.writeState(
                                context,
                                _expandedSpanId,
                                identifier: _spanKey,
                              );
                            });
                          },
                          onCopyPayload: () => _copyJson(
                            context,
                            {
                              'id': span.id,
                              'parent_id': span.parentId,
                              'trace_id': span.traceId,
                              'kind': span.kind.name,
                              'duration_ms': span.durationMs,
                              if (span.ttftMs != null) 'ttft_ms': span.ttftMs,
                              'payload': span.payload,
                            },
                            span.name,
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(ShadThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: theme.colorScheme.muted,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Icon(
                Icons.timeline_rounded,
                size: 18,
                color: theme.colorScheme.mutedForeground,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '暂无运行链路数据',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.foreground,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '选择或发起一次对话，实时查看路由、模型首字、工具调用耗时与链路瀑布图。',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                height: 1.45,
                color: theme.colorScheme.mutedForeground,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricGrid(ShadThemeData theme, RunTraceSummary summary) {
    final totalLabel = summary.totalDurationMs != null
        ? formatAgUiDuration(summary.totalDurationMs)
        : '--';
    final ttftLabel =
        summary.ttftMs != null ? formatAgUiDuration(summary.ttftMs) : '--';

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _MetricTile(
                label: '总耗时',
                value: totalLabel,
                icon: Icons.timer_outlined,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _MetricTile(
                label: '首字延迟',
                value: ttftLabel,
                icon: Icons.flash_on_rounded,
                color: Colors.amber.shade700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _MetricTile(
                label: '模型 / 工具',
                value: '${summary.modelCalls} / ${summary.toolCalls}',
                icon: Icons.hub_outlined,
                color: Colors.teal,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _MetricTile(
                label: '事件流',
                value: '${summary.eventCount}',
                icon: Icons.waves_rounded,
                color: theme.colorScheme.mutedForeground,
              ),
            ),
          ],
        ),
        if (summary.contextTokens != null && summary.contextWindow != null) ...[
          const SizedBox(height: 8),
          _ContextBudgetCard(summary: summary),
        ],
      ],
    );
  }
}

class _ContextBudgetCard extends StatelessWidget {
  final RunTraceSummary summary;

  const _ContextBudgetCard({required this.summary});

  String _fmtK(int n) {
    if (n < 1000) return '$n';
    final k = n / 1000;
    return k >= 10 ? '${k.toStringAsFixed(0)}k' : '${k.toStringAsFixed(1)}k';
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final tokens = summary.contextTokens ?? 0;
    final window = summary.contextWindow ?? 32768;
    final util =
        summary.contextUtilization ?? (tokens / window).clamp(0.0, 1.0);
    final pct = (util * 100).round();
    final Color barColor;
    if (util >= 0.80) {
      barColor = theme.colorScheme.destructive;
    } else if (util >= 0.65) {
      barColor = Colors.amber.shade700;
    } else {
      barColor = theme.colorScheme.primary;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.muted.withValues(alpha: 0.48),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.colorScheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.memory_rounded, size: 12, color: barColor),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  'Context ${_fmtK(tokens)} / ${_fmtK(window)}',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    fontFamily: 'SF Mono',
                    fontFamilyFallback: agUiMonoFonts,
                    color: theme.colorScheme.foreground,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                '$pct%',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  fontFamily: 'SF Mono',
                  fontFamilyFallback: agUiMonoFonts,
                  color: barColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: util.clamp(0.02, 1.0),
              minHeight: 4,
              backgroundColor: theme.colorScheme.border.withValues(alpha: 0.5),
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
          if (summary.injectedMemoryCount > 0 || summary.compactionCount > 0) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (summary.injectedMemoryCount > 0)
                  _TinyPill(
                    label: '记忆命中 ${summary.injectedMemoryCount}',
                    color: Colors.cyan.shade700,
                  ),
                if (summary.compactionCount > 0)
                  _TinyPill(
                    label: '压缩 ${summary.compactionCount} 次',
                    color: Colors.orange.shade700,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TinyPill extends StatelessWidget {
  final String label;
  final Color color;

  const _TinyPill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _MetricTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.muted.withValues(alpha: 0.48),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.colorScheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 12, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 10,
                    color: theme.colorScheme.mutedForeground,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              fontFamily: 'SF Mono',
              fontFamilyFallback: agUiMonoFonts,
              color: theme.colorScheme.foreground,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _SpanRow extends StatelessWidget {
  final TraceSpan span;
  final int windowStartAt;
  final int windowEndAt;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback onCopyPayload;

  const _SpanRow({
    required this.span,
    required this.windowStartAt,
    required this.windowEndAt,
    required this.expanded,
    required this.onToggle,
    required this.onCopyPayload,
  });

  Color _kindColor(ShadThemeData theme) {
    if (span.status == TraceSpanStatus.error) return theme.colorScheme.destructive;
    if (span.status == TraceSpanStatus.waiting) return Colors.amber.shade700;
    if (span.status == TraceSpanStatus.denied) return Colors.blueGrey;
    switch (span.kind) {
      case TraceSpanKind.run:
        return theme.colorScheme.primary;
      case TraceSpanKind.step:
        return Colors.indigo;
      case TraceSpanKind.skill:
        return Colors.purple;
      case TraceSpanKind.context:
        return Colors.orange.shade700;
      case TraceSpanKind.memory:
        return Colors.cyan.shade700;
      case TraceSpanKind.model:
        return Colors.blue;
      case TraceSpanKind.reasoning:
        return Colors.deepPurple;
      case TraceSpanKind.tool:
        return Colors.teal;
      case TraceSpanKind.approval:
        return Colors.orange.shade700;
      case TraceSpanKind.security:
        return Colors.amber.shade800;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final accent = _kindColor(theme);
    final totalWindow = (windowEndAt - windowStartAt).clamp(1, 1 << 30);
    final startOffset = ((span.startAt - windowStartAt) / totalWindow).clamp(
      0.0,
      0.95,
    );
    final durRatio = (span.effectiveDurationMs / totalWindow).clamp(0.04, 1.0 - startOffset);
    final indent = (span.depth.clamp(0, 2) * 10).toDouble();
    final durText = span.durationMs != null
        ? formatAgUiDuration(span.durationMs)
        : (span.status == TraceSpanStatus.running ? '运行中' : '--');

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: expanded
            ? theme.colorScheme.muted.withValues(alpha: 0.55)
            : theme.colorScheme.muted.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: expanded
              ? accent.withValues(alpha: 0.45)
              : theme.colorScheme.border.withValues(alpha: 0.7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onToggle,
              child: Padding(
                padding: EdgeInsets.fromLTRB(8 + indent, 7, 8, 7),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            span.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.foreground,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          durText,
                          style: TextStyle(
                            fontSize: 10,
                            fontFamily: 'SF Mono',
                            fontFamilyFallback: agUiMonoFonts,
                            color: accent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    if (span.detail != null && span.detail!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Padding(
                        padding: const EdgeInsets.only(left: 13),
                        child: Text(
                          span.detail!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            color: theme.colorScheme.mutedForeground,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 5),
                    // Waterfall bar
                    Padding(
                      padding: const EdgeInsets.only(left: 13),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final barW = constraints.maxWidth;
                          final left = (barW * startOffset).clamp(0.0, barW - 4);
                          final width = (barW * durRatio).clamp(4.0, barW - left);
                          return Container(
                            height: 4,
                            width: barW,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.border.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Stack(
                              children: [
                                Positioned(
                                  left: left,
                                  top: 0,
                                  bottom: 0,
                                  width: width,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: accent,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (expanded)
            Container(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: theme.colorScheme.border.withValues(alpha: 0.6),
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'span: ${span.id}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontFamily: 'SF Mono',
                            fontFamilyFallback: agUiMonoFonts,
                            color: theme.colorScheme.mutedForeground,
                          ),
                        ),
                      ),
                      ZoraIconButton(
                        icon: Icons.copy_rounded,
                        size: 22,
                        iconSize: 12,
                        tooltip: '复制节点详情',
                        onPressed: onCopyPayload,
                      ),
                    ],
                  ),
                  if (span.parentId != null)
                    Text(
                      'parent: ${span.parentId}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontFamily: 'SF Mono',
                        fontFamilyFallback: agUiMonoFonts,
                        color: theme.colorScheme.mutedForeground,
                      ),
                    ),
                  if (span.payload.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.background,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: theme.colorScheme.border),
                      ),
                      child: SelectableText(
                        const JsonEncoder.withIndent('  ').convert(span.payload),
                        style: TextStyle(
                          fontSize: 9.5,
                          fontFamily: 'SF Mono',
                          fontFamilyFallback: agUiMonoFonts,
                          color: theme.colorScheme.foreground,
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
