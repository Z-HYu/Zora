// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'run_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Provides the Runs gateway backed by the current application transport.
///
/// Keep it alive because the application Runs binding depends on it.
/// Constructing the repository does not create a socket or subscribe to events.

@ProviderFor(runRepository)
final runRepositoryProvider = RunRepositoryProvider._();

/// Provides the Runs gateway backed by the current application transport.
///
/// Keep it alive because the application Runs binding depends on it.
/// Constructing the repository does not create a socket or subscribe to events.

final class RunRepositoryProvider
    extends $FunctionalProvider<RunRepository, RunRepository, RunRepository>
    with $Provider<RunRepository> {
  /// Provides the Runs gateway backed by the current application transport.
  ///
  /// Keep it alive because the application Runs binding depends on it.
  /// Constructing the repository does not create a socket or subscribe to events.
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

/// Creates and starts the one application-scoped legacy Runs binding.
///
/// The bootstrap eagerly reads it before connecting. Keeping it alive prevents
/// route or widget changes from stopping event reduction. Container disposal
/// cancels the ViewModel subscriptions. During R2, replace this single writer
/// with the confirmed Run projection; never start a second reducer.

@ProviderFor(legacyRunBinding)
final legacyRunBindingProvider = LegacyRunBindingProvider._();

/// Creates and starts the one application-scoped legacy Runs binding.
///
/// The bootstrap eagerly reads it before connecting. Keeping it alive prevents
/// route or widget changes from stopping event reduction. Container disposal
/// cancels the ViewModel subscriptions. During R2, replace this single writer
/// with the confirmed Run projection; never start a second reducer.

final class LegacyRunBindingProvider
    extends
        $FunctionalProvider<
          LegacyRunBinding,
          LegacyRunBinding,
          LegacyRunBinding
        >
    with $Provider<LegacyRunBinding> {
  /// Creates and starts the one application-scoped legacy Runs binding.
  ///
  /// The bootstrap eagerly reads it before connecting. Keeping it alive prevents
  /// route or widget changes from stopping event reduction. Container disposal
  /// cancels the ViewModel subscriptions. During R2, replace this single writer
  /// with the confirmed Run projection; never start a second reducer.
  LegacyRunBindingProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'legacyRunBindingProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$legacyRunBindingHash();

  @$internal
  @override
  $ProviderElement<LegacyRunBinding> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  LegacyRunBinding create(Ref ref) {
    return legacyRunBinding(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(LegacyRunBinding value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<LegacyRunBinding>(value),
    );
  }
}

String _$legacyRunBindingHash() => r'5f764cc752ac99196bc6b4b884504d586a985eca';
