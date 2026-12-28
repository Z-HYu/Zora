// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'thread_list_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Local sidebar choices survive layout changes, but never cross Runtime
/// identities. They do not alter the server's thread list or active run.

@ProviderFor(ThreadListController)
final threadListControllerProvider = ThreadListControllerProvider._();

/// Local sidebar choices survive layout changes, but never cross Runtime
/// identities. They do not alter the server's thread list or active run.
final class ThreadListControllerProvider
    extends
        $NotifierProvider<ThreadListController, Map<String, ThreadPlacement>> {
  /// Local sidebar choices survive layout changes, but never cross Runtime
  /// identities. They do not alter the server's thread list or active run.
  ThreadListControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'threadListControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$threadListControllerHash();

  @$internal
  @override
  ThreadListController create() => ThreadListController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Map<String, ThreadPlacement> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Map<String, ThreadPlacement>>(value),
    );
  }
}

String _$threadListControllerHash() =>
    r'ad5cc2e90396a9f9ea3d40f184a61f31ff505f34';

/// Local sidebar choices survive layout changes, but never cross Runtime
/// identities. They do not alter the server's thread list or active run.

abstract class _$ThreadListController
    extends $Notifier<Map<String, ThreadPlacement>> {
  Map<String, ThreadPlacement> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref
            as $Ref<Map<String, ThreadPlacement>, Map<String, ThreadPlacement>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<
                Map<String, ThreadPlacement>,
                Map<String, ThreadPlacement>
              >,
              Map<String, ThreadPlacement>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
