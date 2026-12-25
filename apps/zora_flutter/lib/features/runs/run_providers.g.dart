// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'run_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Bridges the single application projection to existing Listenable widgets.
/// Disposing an adapter never stops the underlying projection.

@ProviderFor(runBinding)
final runBindingProvider = RunBindingProvider._();

/// Bridges the single application projection to existing Listenable widgets.
/// Disposing an adapter never stops the underlying projection.

final class RunBindingProvider
    extends $FunctionalProvider<RunBinding, RunBinding, RunBinding>
    with $Provider<RunBinding> {
  /// Bridges the single application projection to existing Listenable widgets.
  /// Disposing an adapter never stops the underlying projection.
  RunBindingProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'runBindingProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$runBindingHash();

  @$internal
  @override
  $ProviderElement<RunBinding> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  RunBinding create(Ref ref) {
    return runBinding(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RunBinding value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RunBinding>(value),
    );
  }
}

String _$runBindingHash() => r'39ad3e3e8c42b7a2b03e764aaacab98b8cf552e9';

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
