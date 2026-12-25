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

/// Creates and starts the one application-scoped Runs binding.
///
/// The bootstrap eagerly reads it before connecting. Keeping it alive prevents
/// route or widget changes from stopping event reduction. Container disposal
/// cancels the ViewModel subscriptions.

@ProviderFor(runBinding)
final runBindingProvider = RunBindingProvider._();

/// Creates and starts the one application-scoped Runs binding.
///
/// The bootstrap eagerly reads it before connecting. Keeping it alive prevents
/// route or widget changes from stopping event reduction. Container disposal
/// cancels the ViewModel subscriptions.

final class RunBindingProvider
    extends $FunctionalProvider<RunBinding, RunBinding, RunBinding>
    with $Provider<RunBinding> {
  /// Creates and starts the one application-scoped Runs binding.
  ///
  /// The bootstrap eagerly reads it before connecting. Keeping it alive prevents
  /// route or widget changes from stopping event reduction. Container disposal
  /// cancels the ViewModel subscriptions.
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

String _$runBindingHash() => r'b60751d3bbcf4873db141511c14d63d507049e85';
