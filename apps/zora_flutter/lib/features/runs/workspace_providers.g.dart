// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'workspace_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// A narrow view of the confirmed controls and labels for the selected thread.
/// Watching the list separately keeps lookup work off the delta path.

@ProviderFor(selectedThreadSummary)
final selectedThreadSummaryProvider = SelectedThreadSummaryProvider._();

/// A narrow view of the confirmed controls and labels for the selected thread.
/// Watching the list separately keeps lookup work off the delta path.

final class SelectedThreadSummaryProvider
    extends
        $FunctionalProvider<
          ({
            String? activeRunId,
            String? modelId,
            String? status,
            String? title,
          }),
          ({
            String? activeRunId,
            String? modelId,
            String? status,
            String? title,
          }),
          ({
            String? activeRunId,
            String? modelId,
            String? status,
            String? title,
          })
        >
    with
        $Provider<
          ({
            String? activeRunId,
            String? modelId,
            String? status,
            String? title,
          })
        > {
  /// A narrow view of the confirmed controls and labels for the selected thread.
  /// Watching the list separately keeps lookup work off the delta path.
  SelectedThreadSummaryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'selectedThreadSummaryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$selectedThreadSummaryHash();

  @$internal
  @override
  $ProviderElement<
    ({String? activeRunId, String? modelId, String? status, String? title})
  >
  $createElement($ProviderPointer pointer) => $ProviderElement(pointer);

  @override
  ({String? activeRunId, String? modelId, String? status, String? title})
  create(Ref ref) {
    return selectedThreadSummary(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(
    ({String? activeRunId, String? modelId, String? status, String? title})
    value,
  ) {
    return $ProviderOverride(
      origin: this,
      providerOverride:
          $SyncValueProvider<
            ({
              String? activeRunId,
              String? modelId,
              String? status,
              String? title,
            })
          >(value),
    );
  }
}

String _$selectedThreadSummaryHash() =>
    r'9dc2019f9b60ee27191a6af2eef2460cb9dfec6c';

/// Approval badges ignore content replacements that preserve the count.

@ProviderFor(approvalCount)
final approvalCountProvider = ApprovalCountProvider._();

/// Approval badges ignore content replacements that preserve the count.

final class ApprovalCountProvider extends $FunctionalProvider<int, int, int>
    with $Provider<int> {
  /// Approval badges ignore content replacements that preserve the count.
  ApprovalCountProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'approvalCountProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$approvalCountHash();

  @$internal
  @override
  $ProviderElement<int> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  int create(Ref ref) {
    return approvalCount(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(int value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<int>(value),
    );
  }
}

String _$approvalCountHash() => r'7802ac184a1f9b2eac036d9f2702dfbab48f111e';
