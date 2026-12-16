/// 选中 run 的详情区：标题栏 + [RunTimeline]。
///
/// # 本文件包含
/// - 从 [RunViewModel.runs] 解析标题 / status 指示点
/// - 嵌入 [RunTimeline]（key = runId）
/// - 「返回主控台」→ [RunViewModel.selectRun](null)
///
/// # 未来扩展
/// - 操作菜单：cancel / export timeline / 复制 runId
/// - Inspector 摘要（tool 次数、耗时）可从 timeline state 计算后展示
/// - 勿在此 listen AgentClient；只读 viewModel
library;

import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../ui/widgets/zora_icon_button.dart';
import '../run_view_model.dart';
import 'run_timeline.dart';

/// Selected-run header + event timeline.
class RunDetailPane extends StatelessWidget {
  final RunViewModel viewModel;
  final String runId;

  const RunDetailPane({
    super.key,
    required this.viewModel,
    required this.runId,
  });

  Map<String, dynamic>? _findRun() {
    for (final r in viewModel.runs) {
      if (r is Map && r['id'] == runId) {
        return Map<String, dynamic>.from(r);
      }
    }
    return null;
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'running':
        return Colors.blue;
      case 'paused':
        return Colors.orange;
      case 'waiting_for_approval':
        return Colors.amber.shade700;
      case 'failed':
        return Colors.red;
      case 'completed':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'running':
        return 'AG-UI 流式输出中';
      case 'paused':
        return '已暂停';
      case 'waiting_for_approval':
        return '等待确认';
      case 'completed':
        return '已完成';
      case 'failed':
        return '运行失败';
      case 'cancelled':
        return '已取消';
      default:
        return '会话';
    }
  }

  String _modelName(Map<String, dynamic>? runObj) {
    final pinnedId = runObj?['modelId']?.toString();
    Map<String, dynamic>? selected;
    for (final model in viewModel.models) {
      if (model['id']?.toString() == pinnedId ||
          (pinnedId == null && model['isActive'] == 1)) {
        selected = model;
        break;
      }
    }
    return selected?['name']?.toString() ?? '选择模型';
  }

  @override
  Widget build(BuildContext context) {
    final runObj = _findRun();
    final theme = ShadTheme.of(context);
    final headerBg = theme.colorScheme.card;
    final borderColor = theme.colorScheme.border;
    final labelColor = theme.colorScheme.foreground;
    final status = runObj?['status']?.toString() ?? 'unknown';
    final isRunning = status == 'running';
    final isPaused = status == 'paused';
    final modelName = _modelName(runObj);

    Widget buildTitleRow({required bool showRunId}) {
      return Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              color: _statusColor(status),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              runObj != null
                  ? viewModel.cleanTitle(runObj['title']?.toString())
                  : '运行详情',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: labelColor,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 2,
            ),
            decoration: BoxDecoration(
              color: _statusColor(status).withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              _statusLabel(status),
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: _statusColor(status),
              ),
            ),
          ),
          if (showRunId) ...[
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 110),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 1,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.muted,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  runId,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    color: Colors.grey,
                  ),
                ),
              ),
            ),
          ],
        ],
      );
    }

    Widget buildModelPicker({required double maxWidth}) {
      return PopupMenuButton<String>(
        enabled: viewModel.models.isNotEmpty,
        tooltip: '切换此会话的模型',
        onSelected: (modelId) => viewModel.setRunModel(runId, modelId),
        itemBuilder: (context) => viewModel.models
            .map(
              (model) => PopupMenuItem<String>(
                value: model['id']?.toString(),
                child: Row(
                  children: [
                    Icon(
                      model['id']?.toString() ==
                              runObj?['modelId']?.toString()
                          ? Icons.check_rounded
                          : Icons.smart_toy_outlined,
                      size: 16,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        model['name']?.toString() ?? '未命名模型',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            )
            .toList(),
        child: _ModelPickerPill(
          maxWidth: maxWidth,
          modelName: modelName,
          enabled: viewModel.models.isNotEmpty,
        ),
      );
    }

    Widget buildPauseButton() {
      return ShadButton.outline(
        size: ShadButtonSize.sm,
        onPressed: isRunning
            ? () => viewModel.pauseRun(runId)
            : () => viewModel.resumeRun(runId),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
              size: 15,
            ),
            const SizedBox(width: 4),
            Text(isPaused ? '继续' : '暂停'),
          ],
        ),
      );
    }

    Widget buildCloseButton() {
      return ZoraIconButton(
        tooltip: '返回主控台',
        icon: Icons.close_rounded,
        iconSize: 17,
        size: 28,
        onPressed: () => viewModel.selectRun(null),
      );
    }

    final showPause = isRunning || isPaused;

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(18, 10, 12, 10),
          decoration: BoxDecoration(
            color: headerBg,
            border: Border(
              bottom: BorderSide(color: borderColor.withValues(alpha: 0.55)),
            ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isCompact = constraints.maxWidth < 400;
              if (isCompact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: buildTitleRow(showRunId: false)),
                        const SizedBox(width: 4),
                        buildCloseButton(),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        buildModelPicker(maxWidth: 148),
                        if (showPause) buildPauseButton(),
                      ],
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(
                    child: buildTitleRow(showRunId: constraints.maxWidth >= 560),
                  ),
                  const SizedBox(width: 10),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      buildModelPicker(maxWidth: 148),
                      if (showPause) ...[
                        const SizedBox(width: 6),
                        buildPauseButton(),
                      ],
                      const SizedBox(width: 4),
                      buildCloseButton(),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
        Expanded(
          child: RunTimeline(
            key: ValueKey(runId),
            viewModel: viewModel,
            filterRunId: runId,
          ),
        ),
      ],
    );
  }
}

class _ModelPickerPill extends StatefulWidget {
  final double maxWidth;
  final String modelName;
  final bool enabled;

  const _ModelPickerPill({
    required this.maxWidth,
    required this.modelName,
    required this.enabled,
  });

  @override
  State<_ModelPickerPill> createState() => _ModelPickerPillState();
}

class _ModelPickerPillState extends State<_ModelPickerPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final baseBg = theme.colorScheme.muted;
    final hoverBg = theme.colorScheme.accent;
    final bgColor = _hovered && widget.enabled
        ? hoverBg.withValues(alpha: 0.72)
        : baseBg.withValues(alpha: 0.55);

    return MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: widget.enabled ? (_) => setState(() => _hovered = true) : null,
      onExit: widget.enabled ? (_) => setState(() => _hovered = false) : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        constraints: BoxConstraints(maxWidth: widget.maxWidth),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: _hovered && widget.enabled
                ? theme.colorScheme.primary.withValues(alpha: 0.35)
                : theme.colorScheme.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.auto_awesome_outlined,
              size: 14,
              color: theme.colorScheme.mutedForeground,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                widget.modelName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.foreground,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 16,
              color: theme.colorScheme.mutedForeground,
            ),
          ],
        ),
      ),
    );
  }
}
