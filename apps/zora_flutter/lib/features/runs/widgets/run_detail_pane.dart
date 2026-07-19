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

  @override
  Widget build(BuildContext context) {
    final runObj = _findRun();
    final theme = ShadTheme.of(context);
    final headerBg = theme.colorScheme.card;
    final borderColor = theme.colorScheme.border;
    final labelColor = theme.colorScheme.foreground;

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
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
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: runObj != null && runObj['status'] == 'running'
                              ? Colors.blue
                              : Colors.green,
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
                  const Text(
                    '本地运行宿主：Apple M2 Macbook Engine (127.0.0.1)',
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ],
              ),
              ShadButton.outline(
                size: ShadButtonSize.sm,
                onPressed: () => viewModel.selectRun(null),
                child: const Text('返回主控台'),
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
