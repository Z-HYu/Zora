import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'run_projection.dart';

part 'run_drafts.g.dart';

/// The Runtime generation and thread ID of the editor. Null denotes home.
typedef DraftOwner = (int, String?);

/// In-memory text and selection only. No controller, attachment or IME session
/// may outlive its editor. An older home draft can be temporarily displaced
/// when the selected conversation is deleted.
final class RunDraftState {
  const RunDraftState._(
    this._scope, [
    this._values = const {},
    this._parked = const [],
  ]);

  final int _scope;
  final Map<String?, TextEditingValue> _values;
  final List<TextEditingValue> _parked;

  /// Returns an empty editor for a new conversation or retired scope.
  TextEditingValue forEditor(DraftOwner owner) => owner.$1 == _scope
      ? _values[owner.$2] ?? TextEditingValue.empty
      : TextEditingValue.empty;
}

/// Owns unsent text for one application container, including while the editor
/// is unmounted. Only selection, removal and identity changes affect ownership.
/// Keystrokes never update the Runs projection or its timeline subscribers.
@Riverpod(keepAlive: true)
class RunDrafts extends _$RunDrafts {
  @override
  RunDraftState build() {
    ref.listen(
      runProjectionProvider.select(
        (s) => (
          scope: s.scope,
          selected: s.selectedThreadId,
          threads: s.workspace.threads,
        ),
      ),
      (previous, next) {
        if (state._scope != next.scope) {
          state = RunDraftState._(next.scope);
          return;
        }
        if (previous == null) return;
        if (!identical(previous.threads, next.threads)) {
          _retireDeletedThreads(previous.selected);
        }
        if (next.selected != null && previous.selected == null) _resumeHome();
      },
    );
    return RunDraftState._(ref.read(runProjectionProvider).scope);
  }

  /// Reads the last edit when mounting or switching editors.
  TextEditingValue read(DraftOwner owner) => state.forEditor(owner);

  /// Stores edits against their original owner, including selection changes.
  /// Stale callbacks cannot recreate drafts on a different Runtime.
  void edit(DraftOwner owner, TextEditingValue value) {
    if (owner.$1 != state._scope) return;
    final id = owner.$2;
    final draft = value.copyWith(composing: TextRange.empty);
    final current = state._values[id];
    if (draft == current || (current == null && draft.text.isEmpty)) return;
    final values = {...state._values};
    if (draft.text.isEmpty) {
      values.remove(id);
    } else {
      values[id] = draft;
    }
    state = RunDraftState._(state._scope, values, state._parked);
  }

  /// A send can synchronously select a new ID. Consume only the editor that
  /// submitted the text and leave any older home drafts available for later.
  void submitted(DraftOwner owner) {
    if (owner.$1 != state._scope) return;
    edit(owner, TextEditingValue.empty);
    if (owner.$2 == null) _resumeHome();
  }

  // A list refresh can retire several threads together. Only the selected
  // draft moves to home, and a transient omission never counts as deletion.
  void _retireDeletedThreads(String? selected) {
    if (state._values.isEmpty) return;
    final removed = ref.read(runProjectionProvider.notifier).wasThreadRemoved;
    if (!state._values.keys.whereType<String>().any(removed)) return;
    final values = {...state._values}
      ..removeWhere((id, _) => id != null && removed(id));
    var parked = state._parked;
    if (selected != null && removed(selected)) {
      if (state._values[selected] case final draft?) {
        if (values[null] case final home?) parked = [...parked, home];
        values[null] = draft;
      }
    }
    state = RunDraftState._(state._scope, values, parked);
  }

  // Never replace the text under the cursor as the user clears the field.
  void _resumeHome() {
    final parked = state._parked;
    if (state._values.containsKey(null) || parked.isEmpty) return;
    state = RunDraftState._(state._scope, {
      ...state._values,
      null: parked.last,
    }, parked.sublist(0, parked.length - 1));
  }
}
