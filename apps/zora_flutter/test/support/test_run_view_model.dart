import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zora_flutter/features/runs/run_providers.dart';
import 'package:zora_flutter/features/runs/run_repository.dart';
import 'package:zora_flutter/features/runs/run_view_model.dart';

/// Owns an isolated projection for tests that mount the compatibility view
/// model directly. The test retains ownership of the repository's transport.
class TestRunViewModel extends RunViewModel {
  TestRunViewModel({required RunRepository repository})
    : this._(
        ProviderContainer(
          retry: (_, _) => null,
          overrides: [runRepositoryProvider.overrideWithValue(repository)],
        ),
      );

  TestRunViewModel._(this._container)
    : super(
        _container.read(runProjectionProvider.notifier),
        _container.read(runRepositoryProvider),
        _container.read(runDraftsProvider.notifier),
      );

  final ProviderContainer _container;
  bool _disposed = false;

  @override
  void dispose() {
    // Widget tests can release pending read timers before the test binding's
    // timer check and still register a tearDown for assertion failures.
    if (_disposed) return;
    _disposed = true;
    super.dispose();
    _container.dispose();
  }
}
