// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'skill_catalog.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Borrows the shared event fan-out and owns just the Skill reply routing.

@ProviderFor(skillsRepository)
final skillsRepositoryProvider = SkillsRepositoryProvider._();

/// Borrows the shared event fan-out and owns just the Skill reply routing.

final class SkillsRepositoryProvider
    extends
        $FunctionalProvider<
          SkillsRepository,
          SkillsRepository,
          SkillsRepository
        >
    with $Provider<SkillsRepository> {
  /// Borrows the shared event fan-out and owns just the Skill reply routing.
  SkillsRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'skillsRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$skillsRepositoryHash();

  @$internal
  @override
  $ProviderElement<SkillsRepository> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  SkillsRepository create(Ref ref) {
    return skillsRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SkillsRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SkillsRepository>(value),
    );
  }
}

String _$skillsRepositoryHash() => r'1fddaa2e5d4d832f193d003b8913a57fea48db6a';

/// One list request per Runtime at a time. Invalidations during a read request
/// one more pass, while concurrent UI readers join the same result.

@ProviderFor(SkillCatalog)
final skillCatalogProvider = SkillCatalogProvider._();

/// One list request per Runtime at a time. Invalidations during a read request
/// one more pass, while concurrent UI readers join the same result.
final class SkillCatalogProvider
    extends $NotifierProvider<SkillCatalog, SkillCatalogState> {
  /// One list request per Runtime at a time. Invalidations during a read request
  /// one more pass, while concurrent UI readers join the same result.
  SkillCatalogProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'skillCatalogProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$skillCatalogHash();

  @$internal
  @override
  SkillCatalog create() => SkillCatalog();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SkillCatalogState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SkillCatalogState>(value),
    );
  }
}

String _$skillCatalogHash() => r'7abe9a779afe75c4830b5783c0e0099a69cfd320';

/// One list request per Runtime at a time. Invalidations during a read request
/// one more pass, while concurrent UI readers join the same result.

abstract class _$SkillCatalog extends $Notifier<SkillCatalogState> {
  SkillCatalogState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<SkillCatalogState, SkillCatalogState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SkillCatalogState, SkillCatalogState>,
              SkillCatalogState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// A new scope, revision or digest creates a separate read. Closing a dialog
/// releases its result, and a late older reply cannot replace the new details.

@ProviderFor(skillDetail)
final skillDetailProvider = SkillDetailFamily._();

/// A new scope, revision or digest creates a separate read. Closing a dialog
/// releases its result, and a late older reply cannot replace the new details.

final class SkillDetailProvider
    extends
        $FunctionalProvider<
          AsyncValue<SkillDetail>,
          SkillDetail,
          FutureOr<SkillDetail>
        >
    with $FutureModifier<SkillDetail>, $FutureProvider<SkillDetail> {
  /// A new scope, revision or digest creates a separate read. Closing a dialog
  /// releases its result, and a late older reply cannot replace the new details.
  SkillDetailProvider._({
    required SkillDetailFamily super.from,
    required SkillDetailKey super.argument,
  }) : super(
         retry: null,
         name: r'skillDetailProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$skillDetailHash();

  @override
  String toString() {
    return r'skillDetailProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<SkillDetail> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<SkillDetail> create(Ref ref) {
    final argument = this.argument as SkillDetailKey;
    return skillDetail(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is SkillDetailProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$skillDetailHash() => r'002d81496a4d3852cbc9c3b1307a866210d6b07e';

/// A new scope, revision or digest creates a separate read. Closing a dialog
/// releases its result, and a late older reply cannot replace the new details.

final class SkillDetailFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<SkillDetail>, SkillDetailKey> {
  SkillDetailFamily._()
    : super(
        retry: null,
        name: r'skillDetailProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// A new scope, revision or digest creates a separate read. Closing a dialog
  /// releases its result, and a late older reply cannot replace the new details.

  SkillDetailProvider call(SkillDetailKey key) =>
      SkillDetailProvider._(argument: key, from: this);

  @override
  String toString() => r'skillDetailProvider';
}
