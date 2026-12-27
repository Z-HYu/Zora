/// Conversation header. Only execution controls address the active run.
library;

import 'package:zora_flutter/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zora_flutter/ui/components/components.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../run_providers.dart';
import '../run_actions.dart';
import '../workspace_providers.dart';
import 'run_timeline.dart';

/// Selected thread header + event timeline.
class RunDetailPane extends ConsumerWidget {
  const RunDetailPane({super.key, required this.threadId});

  final String threadId;

  ZoraTone _statusTone(String status) => switch (status) {
    'running' => ZoraTone.info,
    'paused' || 'waiting_for_approval' => ZoraTone.warning,
    'failed' || 'dispatch_failed' || 'rejected' => ZoraTone.danger,
    'completed' => ZoraTone.success,
    _ => ZoraTone.neutral,
  };

  String _statusLabel(BuildContext context, String status) {
    switch (status) {
      case 'submitting':
      case 'awaiting_ack':
        return context.l10n.runSending;
      case 'accepted':
        return context.l10n.runReceived;
      case 'unknown':
        return context.l10n.runAwaitingConfirmation;
      case 'dispatch_failed':
        return context.l10n.runSendFailed;
      case 'rejected':
        return context.l10n.runRequestRejected;
      case 'running':
        return context.l10n.runAguiStreaming;
      case 'paused':
        return context.l10n.runPaused;
      case 'waiting_for_approval':
        return context.l10n.runAwaitingConfirmation;
      case 'completed':
        return context.l10n.runCompleted;
      case 'failed':
        return context.l10n.runFailed;
      case 'cancelled':
        return context.l10n.runCancelled;
      default:
        return context.l10n.runConversation;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      children: [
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
              ref.watch(runActionsProvider),
              summary.title,
              summary.status,
              active,
              busy,
            );
          },
        ),
        Expanded(
          child: RunTimeline(key: ValueKey(threadId), filterThreadId: threadId),
        ),
      ],
    );
  }

  Widget _header(
    BuildContext context,
    RunActions actions,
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
              title ?? context.l10n.runDetails,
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
          ZoraBadge(_statusLabel(context, status), tone: _statusTone(status)),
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
            ? () => actions.pauseRun(runId)
            : () => actions.resumeRun(runId),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
              size: 15,
            ),
            const SizedBox(width: 4),
            Text(isPaused ? context.l10n.runResume : context.l10n.runPause),
          ],
        ),
      );
    }

    Widget buildCloseButton() {
      return ZoraIconButton(
        tooltip: context.l10n.runBackToDashboard,
        icon: Icons.close_rounded,
        iconSize: 17,
        size: 28,
        onPressed: () => actions.selectThread(null),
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
