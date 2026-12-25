import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../agent_client/event_reducer.dart';
import 'run_view_model.dart';
import 'state/run_drafts.dart';
import 'state/run_projection.dart';

export '../../agent_client/run_operation.dart';
export 'state/run_drafts.dart';
export 'state/run_projection.dart';
export 'state/runs_snapshot.dart';

part 'run_providers.g.dart';

/// Borrowed UI adapter. The notifier, not the adapter, owns event reduction.
final class RunBinding {
  const RunBinding(this.viewModel);
  final RunViewModel viewModel;
}

/// Bridges the single application projection to existing Listenable widgets.
/// Disposing an adapter never stops the underlying projection.
@Riverpod(keepAlive: true)
RunBinding runBinding(Ref ref) {
  final vm = RunViewModel(
    ref.watch(runProjectionProvider.notifier),
    ref.watch(runRepositoryProvider),
    ref.watch(runDraftsProvider.notifier),
  );
  ref.onDispose(vm.dispose);
  vm.start();
  return RunBinding(vm);
}

/// Reads one immutable thread timeline without starting I/O. A reader retained
/// across an endpoint switch cannot accidentally follow a reused thread ID.
@riverpod
RunTimelineState threadTimeline(Ref ref, ({int scope, String threadId}) key) =>
    ref.watch(
      runProjectionProvider.select(
        (snapshot) => snapshot.scope == key.scope
            ? snapshot.timelineFor(key.threadId)
            : const RunTimelineState(),
      ),
    );
