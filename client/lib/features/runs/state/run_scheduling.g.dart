// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'run_scheduling.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(runFrameScheduler)
final runFrameSchedulerProvider = RunFrameSchedulerProvider._();

final class RunFrameSchedulerProvider
    extends
        $FunctionalProvider<
          RunFrameScheduler?,
          RunFrameScheduler?,
          RunFrameScheduler?
        >
    with $Provider<RunFrameScheduler?> {
  RunFrameSchedulerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'runFrameSchedulerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$runFrameSchedulerHash();

  @$internal
  @override
  $ProviderElement<RunFrameScheduler?> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  RunFrameScheduler? create(Ref ref) {
    return runFrameScheduler(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RunFrameScheduler? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RunFrameScheduler?>(value),
    );
  }
}

String _$runFrameSchedulerHash() => r'cf1a1903106aaf14eaa53fe412ffc60a1742ee01';

@ProviderFor(runCacheBudget)
final runCacheBudgetProvider = RunCacheBudgetProvider._();

final class RunCacheBudgetProvider
    extends $FunctionalProvider<RunCacheBudget, RunCacheBudget, RunCacheBudget>
    with $Provider<RunCacheBudget> {
  RunCacheBudgetProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'runCacheBudgetProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$runCacheBudgetHash();

  @$internal
  @override
  $ProviderElement<RunCacheBudget> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  RunCacheBudget create(Ref ref) {
    return runCacheBudget(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RunCacheBudget value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RunCacheBudget>(value),
    );
  }
}

String _$runCacheBudgetHash() => r'dd026cc686bc042b2b98cef82ea113a8d3af9522';
