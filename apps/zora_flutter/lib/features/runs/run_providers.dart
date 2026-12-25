import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../app/app_providers.dart';
import 'run_repository.dart';
import 'run_view_model.dart';

part 'run_providers.g.dart';

/// Provides the Runs gateway backed by the current application transport.
///
/// Keep it alive because the application Runs binding depends on it.
/// Constructing the repository does not create a socket or subscribe to events.
@Riverpod(keepAlive: true)
RunRepository runRepository(Ref ref) =>
    RunRepository(client: ref.watch(agentTransportProvider));

/// R0 migration handle for the single-writer Runs ViewModel.
///
/// The immutable handle exposes a borrowed ViewModel, not reactive state.
/// Legacy widgets still observe Listenable notifications. Do not expose the
/// mutable ChangeNotifier directly as a generated Provider value.
final class LegacyRunBinding {
  const LegacyRunBinding(this.viewModel);

  /// The original event-reducing ViewModel, borrowed by the shell.
  final RunViewModel viewModel;
}

/// Creates and starts the one application-scoped legacy Runs binding.
///
/// The bootstrap eagerly reads it before connecting. Keeping it alive prevents
/// route or widget changes from stopping event reduction. Container disposal
/// cancels the ViewModel subscriptions. During R2, replace this single writer
/// with the confirmed Run projection; never start a second reducer.
@Riverpod(keepAlive: true)
LegacyRunBinding legacyRunBinding(Ref ref) {
  final vm = RunViewModel(repository: ref.watch(runRepositoryProvider));
  ref.onDispose(vm.dispose);
  vm.start();
  return LegacyRunBinding(vm);
}
