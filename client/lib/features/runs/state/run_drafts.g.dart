// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'run_drafts.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Owns unsent text for one application container, including while the editor
/// is unmounted. Only selection, removal and identity changes affect ownership.
/// Keystrokes never update the Runs projection or its timeline subscribers.

@ProviderFor(RunDrafts)
final runDraftsProvider = RunDraftsProvider._();

/// Owns unsent text for one application container, including while the editor
/// is unmounted. Only selection, removal and identity changes affect ownership.
/// Keystrokes never update the Runs projection or its timeline subscribers.
final class RunDraftsProvider
    extends $NotifierProvider<RunDrafts, RunDraftState> {
  /// Owns unsent text for one application container, including while the editor
  /// is unmounted. Only selection, removal and identity changes affect ownership.
  /// Keystrokes never update the Runs projection or its timeline subscribers.
  RunDraftsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'runDraftsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$runDraftsHash();

  @$internal
  @override
  RunDrafts create() => RunDrafts();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RunDraftState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RunDraftState>(value),
    );
  }
}

String _$runDraftsHash() => r'cedd43c9810ec9bb7710a8e6c7570c11f282e74f';

/// Owns unsent text for one application container, including while the editor
/// is unmounted. Only selection, removal and identity changes affect ownership.
/// Keystrokes never update the Runs projection or its timeline subscribers.

abstract class _$RunDrafts extends $Notifier<RunDraftState> {
  RunDraftState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<RunDraftState, RunDraftState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<RunDraftState, RunDraftState>,
              RunDraftState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
