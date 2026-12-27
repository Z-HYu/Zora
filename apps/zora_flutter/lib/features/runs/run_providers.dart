import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../agent_client/event_reducer.dart';
import '../../app/language_provider.dart';
import '../settings/settings_providers.dart';
import 'run_actions.dart';
import 'state/run_drafts.dart';
import 'state/run_projection.dart';

export '../../agent_client/run_operation.dart';
export 'state/run_drafts.dart';
export 'state/run_projection.dart';
export 'state/runs_snapshot.dart';

part 'run_providers.g.dart';

/// Shares stateless command handlers. Watches notifier identities only, so a
/// new event never rebuilds the callers that merely dispatch actions.
@Riverpod(keepAlive: true)
RunActions runActions(Ref ref) {
  final projection = ref.watch(runProjectionProvider.notifier);
  final repository = ref.watch(runRepositoryProvider);
  final drafts = ref.watch(runDraftsProvider.notifier);
  ref.watch(modelCatalogProvider.notifier);
  return RunActions(
    projection,
    repository,
    drafts,
    () => ref.read(modelCatalogProvider),
    strings: () => ref.read(appStringsProvider),
  );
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
