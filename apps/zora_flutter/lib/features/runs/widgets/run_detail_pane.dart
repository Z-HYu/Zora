/// Conversation header. Only execution controls address the active run.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zora_flutter/ui/components/components.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../run_providers.dart';
import '../run_view_model.dart';
import '../workspace_providers.dart';
import 'run_timeline.dart';

/// Selected thread header + event timeline.
class RunDetailPane extends StatelessWidget {
  final RunViewModel viewModel;
  final String threadId;
  final bool _connected;

  const RunDetailPane({
    super.key,
    required this.viewModel,
    required this.threadId,
  }) : _connected = false;

  /// A scope-backed workspace. Standalone previews can supply the adapter only.
  const RunDetailPane.connected({
    super.key,
    required this.viewModel,
    required this.threadId,
  }) : _connected = true;

  Map<String, dynamic>? _findThread() {
    for (final r in viewModel.threads) {
      if (r['id'] == threadId) {
        return r;
      }
    }
    return null;
  }

  ZoraTone _statusTone(String status) => switch (status) {
    'running' => ZoraTone.info,
    'paused' || 'waiting_for_approval' => ZoraTone.warning,
    'failed' || 'dispatch_failed' || 'rejected' => ZoraTone.danger,
    'completed' => ZoraTone.success,
    _ => ZoraTone.neutral,
  };

  String _statusLabel(String status) {
    switch (status) {
      case 'submitting':
      case 'awaiting_ack':
        return '正在发送';
      case 'accepted':
        return '已接收';
      case 'unknown':
        return '等待确认';
      case 'dispatch_failed':
        return '发送失败';
      case 'rejected':
        return '请求被拒绝';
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
    return Column(
      children: [
        if (_connected)
          Consumer(
            builder: (context, ref, _) {
              final summary = ref.watch(selectedThreadSummaryProvider);
              final active = summary.activeRunId;
              final busy =
                  active != null &&
                  ref.watch(
                    runProjectionProvider.select(
                      (s) =>
                          s.isBusy('run.pause', active) ||
                          s.isBusy('run.resume', active) ||
                          s.isBusy('run.cancel', active),
                    ),
                  );
              return _header(
                context,
                summary.title,
                summary.status,
                active,
                busy,
              );
            },
          )
        else
          _header(
            context,
            _findThread()?['title']?.toString(),
            _findThread()?['status']?.toString(),
            viewModel.confirmedActiveRunId,
            false,
          ),
        Expanded(
          child: _connected
              ? RunTimeline.connected(
                  key: ValueKey(threadId),
                  viewModel: viewModel,
                  filterThreadId: threadId,
                )
              : RunTimeline(
                  key: ValueKey(threadId),
                  viewModel: viewModel,
                  filterThreadId: threadId,
                ),
        ),
      ],
    );
  }

  Widget _header(
    BuildContext context,
    String? title,
    String? rawStatus,
    String? active,
    bool busy,
  ) {
    final theme = ShadTheme.of(context);
    final headerBg = theme.colorScheme.card;
    final borderColor = theme.colorScheme.border;
    final labelColor = theme.colorScheme.foreground;
    final status = rawStatus ?? '';
    final execution = RunStatus.parse(status);
    final isRunning = execution == RunStatus.running;
    final isPaused = execution == RunStatus.paused;

    Widget buildTitleRow({required bool showThreadId}) {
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
              title ?? '会话详情',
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
          if (showThreadId) ...[
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 110),
              child: ZoraBadge(threadId),
            ),
          ],
        ],
      );
    }

    Widget buildPauseButton(String runId) {
      return ZoraButton(
        small: true,
        variant: ZoraButtonVariant.outline,
        onPressed: busy
            ? null
            : isRunning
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
        onPressed: () => viewModel.selectThread(null),
      );
    }

    final showPause = isRunning || isPaused;

    return Container(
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
                child: buildTitleRow(showThreadId: constraints.maxWidth >= 560),
              ),
              if (showPause && active != null) ...[
                const SizedBox(width: 6),
                buildPauseButton(active),
              ],
              const SizedBox(width: 4),
              buildCloseButton(),
            ],
          );
        },
      ),
    );
  }
}
