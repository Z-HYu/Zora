// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'devices_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Uses the transport and preference store restored before bootstrap.

@ProviderFor(devicesRepository)
final devicesRepositoryProvider = DevicesRepositoryProvider._();

/// Uses the transport and preference store restored before bootstrap.

final class DevicesRepositoryProvider
    extends
        $FunctionalProvider<
          DevicesRepository,
          DevicesRepository,
          DevicesRepository
        >
    with $Provider<DevicesRepository> {
  /// Uses the transport and preference store restored before bootstrap.
  DevicesRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'devicesRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$devicesRepositoryHash();

  @$internal
  @override
  $ProviderElement<DevicesRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  DevicesRepository create(Ref ref) {
    return devicesRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DevicesRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DevicesRepository>(value),
    );
  }
}

String _$devicesRepositoryHash() => r'56286f4660d95ec8d00ebb3ead095c21d9a7d967';

/// Owns device replies through the entire application session. Closing the
/// panel must not lose a pairing response or stop token revocation handling.

@ProviderFor(DeviceSession)
final deviceSessionProvider = DeviceSessionProvider._();

/// Owns device replies through the entire application session. Closing the
/// panel must not lose a pairing response or stop token revocation handling.
final class DeviceSessionProvider
    extends $NotifierProvider<DeviceSession, DeviceState> {
  /// Owns device replies through the entire application session. Closing the
  /// panel must not lose a pairing response or stop token revocation handling.
  DeviceSessionProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'deviceSessionProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$deviceSessionHash();

  @$internal
  @override
  DeviceSession create() => DeviceSession();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DeviceState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DeviceState>(value),
    );
  }
}

String _$deviceSessionHash() => r'e280ffbbbe6962e2010f9b4f7ebf46a7c030d837';

/// Owns device replies through the entire application session. Closing the
/// panel must not lose a pairing response or stop token revocation handling.

abstract class _$DeviceSession extends $Notifier<DeviceState> {
  DeviceState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<DeviceState, DeviceState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<DeviceState, DeviceState>,
              DeviceState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Only the desktop panel that requested an offer may display it. Closing
/// that panel retires its listener and expiry timer without affecting the
/// application session that handles incoming pairing confirmations.

@ProviderFor(PairingOffer)
final pairingOfferProvider = PairingOfferProvider._();

/// Only the desktop panel that requested an offer may display it. Closing
/// that panel retires its listener and expiry timer without affecting the
/// application session that handles incoming pairing confirmations.
final class PairingOfferProvider
    extends $NotifierProvider<PairingOffer, PairingCode?> {
  /// Only the desktop panel that requested an offer may display it. Closing
  /// that panel retires its listener and expiry timer without affecting the
  /// application session that handles incoming pairing confirmations.
  PairingOfferProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pairingOfferProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pairingOfferHash();

  @$internal
  @override
  PairingOffer create() => PairingOffer();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PairingCode? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PairingCode?>(value),
    );
  }
}

String _$pairingOfferHash() => r'612e48bd6323de1a04580b921de30b242a7ff600';

/// Only the desktop panel that requested an offer may display it. Closing
/// that panel retires its listener and expiry timer without affecting the
/// application session that handles incoming pairing confirmations.

abstract class _$PairingOffer extends $Notifier<PairingCode?> {
  PairingCode? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<PairingCode?, PairingCode?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<PairingCode?, PairingCode?>,
              PairingCode?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
