// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'right_sidebar_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// One auto-disposed panel selection per shell. The shell forwards only the
/// selected thread's live tool effect from the existing Runtime projection.

@ProviderFor(RightSidebarController)
final rightSidebarControllerProvider = RightSidebarControllerFamily._();

/// One auto-disposed panel selection per shell. The shell forwards only the
/// selected thread's live tool effect from the existing Runtime projection.
final class RightSidebarControllerProvider
    extends $NotifierProvider<RightSidebarController, SidebarState> {
  /// One auto-disposed panel selection per shell. The shell forwards only the
  /// selected thread's live tool effect from the existing Runtime projection.
  RightSidebarControllerProvider._({
    required RightSidebarControllerFamily super.from,
    required Object super.argument,
  }) : super(
         retry: null,
         name: r'rightSidebarControllerProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$rightSidebarControllerHash();

  @override
  String toString() {
    return r'rightSidebarControllerProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  RightSidebarController create() => RightSidebarController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SidebarState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SidebarState>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is RightSidebarControllerProvider &&
        other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$rightSidebarControllerHash() =>
    r'cb7b444b84ebfa35da458636e420bbc3284be3c6';

/// One auto-disposed panel selection per shell. The shell forwards only the
/// selected thread's live tool effect from the existing Runtime projection.

final class RightSidebarControllerFamily extends $Family
    with
        $ClassFamilyOverride<
          RightSidebarController,
          SidebarState,
          SidebarState,
          SidebarState,
          Object
        > {
  RightSidebarControllerFamily._()
    : super(
        retry: null,
        name: r'rightSidebarControllerProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// One auto-disposed panel selection per shell. The shell forwards only the
  /// selected thread's live tool effect from the existing Runtime projection.

  RightSidebarControllerProvider call(Object owner) =>
      RightSidebarControllerProvider._(argument: owner, from: this);

  @override
  String toString() => r'rightSidebarControllerProvider';
}

/// One auto-disposed panel selection per shell. The shell forwards only the
/// selected thread's live tool effect from the existing Runtime projection.

abstract class _$RightSidebarController extends $Notifier<SidebarState> {
  late final _$args = ref.$arg as Object;
  Object get owner => _$args;

  SidebarState build(Object owner);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<SidebarState, SidebarState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SidebarState, SidebarState>,
              SidebarState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args));
  }
}
