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
        return '正在回复';
      case 'paused':
        return '已暂停';
      case 'waiting_for_approval':
        return '等待确认';
      case 'completed':
        return '已完成';
      case 'failed':
        return '运行失败';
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

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(24, 14, 20, 14),
          decoration: BoxDecoration(
            color: headerBg,
            border: Border(bottom: BorderSide(color: borderColor)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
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
                      Text(
                        runObj != null
                            ? viewModel.cleanTitle(runObj['title']?.toString())
                            : '运行详情',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: labelColor,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _statusLabel(status),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _statusColor(status),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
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
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 10,
                            color: Colors.grey,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    runObj?['modelId'] == null
                        ? '跟随默认模型 · 可随时切换此会话的模型'
                        : '此会话已固定模型 · 新回复将使用当前选择',
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.colorScheme.mutedForeground,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PopupMenuButton<String>(
                    enabled: viewModel.models.isNotEmpty,
                    tooltip: '切换此会话的模型',
                    onSelected: (modelId) =>
                        viewModel.setRunModel(runId, modelId),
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
                                Text(model['name']?.toString() ?? '未命名模型'),
                              ],
                            ),
                          ),
                        )
                        .toList(),
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 180),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.muted.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.auto_awesome_outlined,
                            size: 15,
                            color: theme.colorScheme.mutedForeground,
                          ),
                          const SizedBox(width: 7),
                          Flexible(
                            child: Text(
                              modelName,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: labelColor,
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
                  ),
                  const SizedBox(width: 8),
                  ShadButton.outline(
                    size: ShadButtonSize.sm,
                    onPressed: isRunning
                        ? () => viewModel.pauseRun(runId)
                        : isPaused
                        ? () => viewModel.resumeRun(runId)
                        : null,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isPaused
                              ? Icons.play_arrow_rounded
                              : Icons.pause_rounded,
                          size: 16,
                        ),
                        const SizedBox(width: 5),
                        Text(isPaused ? '继续' : '暂停'),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: '返回主控台',
                    onPressed: () => viewModel.selectRun(null),
                    icon: const Icon(Icons.close_rounded, size: 19),
                    color: theme.colorScheme.mutedForeground,
                  ),
                ],
              ),
            ],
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
