/// Reads selection separately from the composer and timeline so streaming
/// updates do not remount the conversation or disturb local text input.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ui/pages/pages.dart';
import 'run_providers.dart';
import 'run_view_model.dart';
import 'workspace_providers.dart';
import 'widgets/run_composer.dart';
import 'widgets/run_detail_pane.dart';

/// Central workspace for the runs feature: home / detail + composer.
class RunPage extends ConsumerWidget {
  final RunViewModel viewModel;
  final GlobalKey<RunComposerState> composerKey;
  final bool showComposer;

  const RunPage({
    super.key,
    required this.viewModel,
    required this.composerKey,
    this.showComposer = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (scope, selectedId) = ref.watch(
      runProjectionProvider.select((s) => (s.scope, s.selectedThreadId)),
    );

    return Column(
      children: [
        Expanded(
          child: selectedId == null
              ? WelcomeHomeConsole(
                  onSuggestionClick: (prompt) {
                    composerKey.currentState?.setPrompt(prompt);
                  },
                )
              : RunDetailPane.connected(
                  key: ValueKey((scope, selectedId)),
                  viewModel: viewModel,
                  threadId: selectedId,
                ),
        ),
        if (showComposer)
          Consumer(
            builder: (context, ref, _) {
              final (active, _) = ref.watch(
                selectedThreadSummaryProvider.select(
                  (row) => (row.activeRunId, row.modelId),
                ),
              );
              final controls = ref.watch(
                runProjectionProvider.select(
                  (s) => (
                    models: s.models,
                    draftModelId: s.draftModelId,
                    canSend: s.canSend,
                    cancelling:
                        active != null && s.isBusy('run.cancel', active),
                    changingModel:
                        active != null && s.isBusy('run.model.set', active),
                  ),
                ),
              );
              return RunComposer(
                key: composerKey,
                viewModel: viewModel,
                cancelling: controls.cancelling,
                changingModel: controls.changingModel,
              );
            },
          ),
      ],
    );
  }
}
