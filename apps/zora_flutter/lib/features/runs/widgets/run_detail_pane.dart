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
import 'package:zora_flutter/ui/components/components.dart';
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

  ZoraTone _statusTone(String status) => switch (status) {
    'running' => ZoraTone.info,
    'paused' || 'waiting_for_approval' => ZoraTone.warning,
    'failed' => ZoraTone.danger,
    'completed' => ZoraTone.success,
    _ => ZoraTone.neutral,
  };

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

    Widget buildTitleRow({required bool showRunId}) {
      return Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              color: ZoraPalette.of(context).tone(_statusTone(status)).ink,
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
          ZoraBadge(_statusLabel(status), tone: _statusTone(status)),
          if (showRunId) ...[
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 110),
              child: ZoraBadge(runId),
            ),
          ],
        ],
      );
    }

    Widget buildPauseButton() {
      return ZoraButton(
        small: true,
        variant: ZoraButtonVariant.outline,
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
              return Row(
                children: [
                  Expanded(
                    child: buildTitleRow(
                      showRunId: constraints.maxWidth >= 560,
                    ),
                  ),
                  if (showPause) ...[
                    const SizedBox(width: 6),
                    buildPauseButton(),
                  ],
                  const SizedBox(width: 4),
                  buildCloseButton(),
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
