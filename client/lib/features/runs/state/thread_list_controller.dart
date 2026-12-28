import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:i18n/i18n.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../app/runtime_events.dart';
import '../thread_export.dart';
import 'run_projection.dart';

part 'thread_list_controller.g.dart';

enum ThreadPlacement { pinned, archived }

/// Local sidebar choices survive layout changes, but never cross Runtime
/// identities. They do not alter the server's thread list or active run.
@Riverpod(keepAlive: true)
class ThreadListController extends _$ThreadListController {
  @override
  Map<String, ThreadPlacement> build() {
    ref.watch(runProjectionProvider.select((s) => s.scope));
    ref.listen(runProjectionProvider.select((s) => s.workspace.threads), (
      _,
      _,
    ) {
      if (state.isEmpty) return;
      final removed = ref.read(runProjectionProvider.notifier).wasThreadRemoved;
      if (state.keys.any(removed)) {
        state = Map.unmodifiable(
          {...state}..removeWhere((id, _) => removed(id)),
        );
      }
    });
    return const {};
  }

  /// Repeating a placement returns the chat to the normal recent list.
  void toggle(int scope, String id, ThreadPlacement placement) {
    if (ref.read(runProjectionProvider).scope != scope) return;
    final next = {...state};
    if (next.remove(id) != placement) next[id] = placement;
    state = Map.unmodifiable(next);
  }

  /// Reads saved text without selecting a conversation or replacing its draft.
  /// Discard results if the user has since changed Runtime or deleted the chat.
  Future<String?> markdown(
    int scope,
    String id,
    String title,
    AppLocalizations strings,
  ) async {
    if (ref.read(runProjectionProvider).scope != scope) return null;
    final result = await exportThreadMarkdown(
      repository: ref.read(runRepositoryProvider),
      source: ref.read(runtimeEventsProvider),
      threadId: id,
      title: title,
      strings: strings,
    );
    if (!ref.mounted ||
        ref.read(runProjectionProvider).scope != scope ||
        ref.read(runProjectionProvider.notifier).wasThreadRemoved(id)) {
      return null;
    }
    return result;
  }
}
