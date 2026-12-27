import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'run_scheduling.g.dart';

/// Schedules a single publication for the next rendering frame. The application
/// injects its vsync scheduler. Headless consumers have no frame clock and
/// publish synchronously by default.
typedef RunFrameScheduler = void Function(void Function() flush);

@Riverpod(keepAlive: true)
RunFrameScheduler? runFrameScheduler(Ref ref) => null;

/// Soft limits for unpinned conversations only. Active, selected and recovering
/// threads retain all their data even if they individually exceed the budget.
final class RunCacheBudget {
  const RunCacheBudget({
    this.threads = 8,
    this.events = 20000,
    this.bytes = 16 * 1024 * 1024,
  }) : assert(threads >= 0 && events >= 0 && bytes >= 0);

  final int threads;
  final int events;
  final int bytes;
}

@Riverpod(keepAlive: true)
RunCacheBudget runCacheBudget(Ref ref) => const RunCacheBudget();
