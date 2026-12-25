// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'run_projection.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Application gateway. Construction does not open a socket or subscribe.

@ProviderFor(runRepository)
final runRepositoryProvider = RunRepositoryProvider._();

/// Application gateway. Construction does not open a socket or subscribe.

final class RunRepositoryProvider
    extends $FunctionalProvider<RunRepository, RunRepository, RunRepository>
    with $Provider<RunRepository> {
  /// Application gateway. Construction does not open a socket or subscribe.
  RunRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'runRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$runRepositoryHash();

  @$internal
  @override
  $ProviderElement<RunRepository> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  RunRepository create(Ref ref) {
    return runRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RunRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RunRepository>(value),
    );
  }
}

String _$runRepositoryHash() => r'b2762e6eae50fdc4ad39a5872495cb96a055ee08';

/// Sole publisher of the Runs workspace and timeline snapshots.
///
/// The application starts this notifier before connecting. Control responses
/// and contiguous run events update working slices in the same synchronous
/// transaction. Only [_publish] exposes them to readers. The owned coordinator
/// outlives all pages and is released with its provider container.

@ProviderFor(RunProjection)
final runProjectionProvider = RunProjectionProvider._();

/// Sole publisher of the Runs workspace and timeline snapshots.
///
/// The application starts this notifier before connecting. Control responses
/// and contiguous run events update working slices in the same synchronous
/// transaction. Only [_publish] exposes them to readers. The owned coordinator
/// outlives all pages and is released with its provider container.
final class RunProjectionProvider
    extends $NotifierProvider<RunProjection, RunsSnapshot> {
  /// Sole publisher of the Runs workspace and timeline snapshots.
  ///
  /// The application starts this notifier before connecting. Control responses
  /// and contiguous run events update working slices in the same synchronous
  /// transaction. Only [_publish] exposes them to readers. The owned coordinator
  /// outlives all pages and is released with its provider container.
  RunProjectionProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'runProjectionProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$runProjectionHash();

  @$internal
  @override
  RunProjection create() => RunProjection();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RunsSnapshot value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RunsSnapshot>(value),
    );
  }
}

String _$runProjectionHash() => r'c52ee2311477e8fb80bb0175e8a2a2e852804bd0';

/// Sole publisher of the Runs workspace and timeline snapshots.
///
/// The application starts this notifier before connecting. Control responses
/// and contiguous run events update working slices in the same synchronous
/// transaction. Only [_publish] exposes them to readers. The owned coordinator
/// outlives all pages and is released with its provider container.

abstract class _$RunProjection extends $Notifier<RunsSnapshot> {
  RunsSnapshot build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<RunsSnapshot, RunsSnapshot>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<RunsSnapshot, RunsSnapshot>,
              RunsSnapshot,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
