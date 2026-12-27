// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'runtime_events.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Fans out a single pair of transport subscriptions within one container.
/// Delivery stays synchronous and ordered. There is no replay on subscription:
/// feature owners that need the first response start before the connection.

@ProviderFor(runtimeEvents)
final runtimeEventsProvider = RuntimeEventsProvider._();

/// Fans out a single pair of transport subscriptions within one container.
/// Delivery stays synchronous and ordered. There is no replay on subscription:
/// feature owners that need the first response start before the connection.

final class RuntimeEventsProvider
    extends $FunctionalProvider<RuntimeEvents, RuntimeEvents, RuntimeEvents>
    with $Provider<RuntimeEvents> {
  /// Fans out a single pair of transport subscriptions within one container.
  /// Delivery stays synchronous and ordered. There is no replay on subscription:
  /// feature owners that need the first response start before the connection.
  RuntimeEventsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'runtimeEventsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$runtimeEventsHash();

  @$internal
  @override
  $ProviderElement<RuntimeEvents> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  RuntimeEvents create(Ref ref) {
    return runtimeEvents(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RuntimeEvents value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RuntimeEvents>(value),
    );
  }
}

String _$runtimeEventsHash() => r'0623f24287fc335596b86240f373e3c299147d56';
