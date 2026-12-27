import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'run_providers.dart';
import 'state/workspace_models.dart';

part 'workspace_providers.g.dart';

/// A narrow view of the confirmed controls and labels for the selected thread.
/// Watching the list separately keeps lookup work off the delta path.
@riverpod
({String? title, String? status, String? activeRunId, String? modelId})
selectedThreadSummary(Ref ref) {
  final (selected, threads) = ref.watch(
    runProjectionProvider.select(
      (s) => (s.selectedThreadId, s.workspace.threads),
    ),
  );
  final row = RunSummary(
    selected == null
        ? null
        : threads.where((row) => row['id'] == selected).firstOrNull,
  );
  return (
    title: row.title,
    status: row.label,
    activeRunId: row.activeRunId,
    modelId: row.modelId,
  );
}

/// Approval badges ignore content replacements that preserve the count.
@riverpod
int approvalCount(Ref ref) => ref.watch(
  runProjectionProvider.select((s) => s.workspace.approvals.length),
);
