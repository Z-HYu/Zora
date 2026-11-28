/// Chrome breakpoints. Values are logical pixels.
///
/// Compact (< 840) is a single-column Control shell with bottom tabs.
/// Above that, desktop chrome applies: run list at ≥ 840, inspector at ≥ 1100
/// (or pinned). 1080p @ 150% ≈ 1280×720 at the default window size;
/// a 1366-wide laptop at 150% is ≈ 910 wide — inspector must collapse.
library;

/// Bottom-tab destinations on the compact Control shell.
enum CompactTab { control, runs, approvals, skills, settings }

abstract final class ShellLayout {
  /// Below this, the right inspector starts closed (user can still pin it).
  static const inspectorMinWidth = 1100.0;

  /// Below this, the run list is hidden so the chat pane stays usable.
  static const runListMinWidth = 840.0;

  /// Below this, [ZoraAppShell] swaps to [CompactChrome] + bottom tabs.
  /// Same value as [runListMinWidth]: a phone never sees a broken desktop
  /// without its sidebar.
  static const compactMaxWidth = runListMinWidth;

  static bool isCompact(double width) => width < compactMaxWidth;

  static bool showInspector({
    required double width,
    required bool userOpen,
    required bool userPinned,
  }) {
    if (!userOpen) return false;
    if (width >= inspectorMinWidth) return true;
    return userPinned;
  }

  static bool showRunList(double width) => width >= runListMinWidth;
}
