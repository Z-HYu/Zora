// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'run_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Shares stateless command handlers. Watches notifier identities only, so a
/// new event never rebuilds the callers that merely dispatch actions.

@ProviderFor(runActions)
final runActionsProvider = RunActionsProvider._();

/// Shares stateless command handlers. Watches notifier identities only, so a
/// new event never rebuilds the callers that merely dispatch actions.

final class RunActionsProvider
    extends $FunctionalProvider<RunActions, RunActions, RunActions>
    with $Provider<RunActions> {
  /// Shares stateless command handlers. Watches notifier identities only, so a
  /// new event never rebuilds the callers that merely dispatch actions.
  RunActionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'runActionsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$runActionsHash();

  @$internal
  @override
  $ProviderElement<RunActions> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  RunActions create(Ref ref) {
    return runActions(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RunActions value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RunActions>(value),
    );
  }
}

String _$runActionsHash() => r'62a808089b66fcf9a2932c399bcf14d0cabb885c';

/// Reads one immutable thread timeline without starting I/O. A reader retained
/// across an endpoint switch cannot accidentally follow a reused thread ID.

@ProviderFor(threadTimeline)
final threadTimelineProvider = ThreadTimelineFamily._();

/// Reads one immutable thread timeline without starting I/O. A reader retained
/// across an endpoint switch cannot accidentally follow a reused thread ID.

final class ThreadTimelineProvider
    extends
        $FunctionalProvider<
          RunTimelineState,
          RunTimelineState,
          RunTimelineState
        >
    with $Provider<RunTimelineState> {
  /// Reads one immutable thread timeline without starting I/O. A reader retained
  /// across an endpoint switch cannot accidentally follow a reused thread ID.
  ThreadTimelineProvider._({
    required ThreadTimelineFamily super.from,
    required ({int scope, String threadId}) super.argument,
  }) : super(
         retry: null,
         name: r'threadTimelineProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$threadTimelineHash();

  @override
  String toString() {
    return r'threadTimelineProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<RunTimelineState> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  RunTimelineState create(Ref ref) {
    final argument = this.argument as ({int scope, String threadId});
    return threadTimeline(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RunTimelineState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RunTimelineState>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ThreadTimelineProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$threadTimelineHash() => r'7ed901dd0610d85871b8dfafd15f6cdf8695ed6e';

/// Reads one immutable thread timeline without starting I/O. A reader retained
/// across an endpoint switch cannot accidentally follow a reused thread ID.

final class ThreadTimelineFamily extends $Family
    with
        $FunctionalFamilyOverride<
          RunTimelineState,
          ({int scope, String threadId})
        > {
  ThreadTimelineFamily._()
    : super(
        retry: null,
        name: r'threadTimelineProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Reads one immutable thread timeline without starting I/O. A reader retained
  /// across an endpoint switch cannot accidentally follow a reused thread ID.

  ThreadTimelineProvider call(({int scope, String threadId}) key) =>
      ThreadTimelineProvider._(argument: key, from: this);

  @override
  String toString() => r'threadTimelineProvider';
}
