import 'package:i18n/i18n.dart';

/// Maps known protocol values at display time. Unknown values remain useful
/// for diagnosing newer Runtime versions without changing event payloads.
extension RunLabels on AppLocalizations {
  String? statusLabel(String? status) => switch (status) {
    'submitting' || 'awaiting_ack' => runSending,
    'accepted' => runReceived,
    'unknown' => runAwaitingConfirmation,
    'dispatch_failed' => runSendFailed,
    'rejected' => runRequestRejected,
    'queued' || 'pending' => runQueue,
    'running' => runRunning,
    'paused' => runPaused,
    'waiting_for_approval' => runWaitingApproval,
    'waiting_for_user_input' => runAwaitingInput,
    'completed' => runCompleted,
    'failed' => runFailed,
    'cancelled' => runCancelled,
    _ => null,
  };

  String taskComplexity(String complexity) => switch (complexity) {
    'simple' => runSimpleTask,
    'complex' => runComplexTask,
    _ => _level(complexity),
  };

  String reasoningMode(String mode, {bool received = false}) => switch (mode) {
    'off' when received => runThinkingStillReceived,
    'off' => runThinkingOff,
    'on' => runThinkingOn,
    'auto' => runThinkingAuto,
    _ => runOtherThinking(_level(mode)),
  };

  String _level(String value) => switch (value) {
    'low' => settingsParamLow,
    'medium' => settingsParamMedium,
    'high' => settingsParamHigh,
    'max' => settingsParamMax,
    _ => value,
  };

  String privacyLabel(String mode) => switch (mode) {
    'local_only' => runLocalOnly,
    'allow_lan' => runAllowLan,
    'allow_cloud' => runAllowCloud,
    _ => mode,
  };

  String compactStrategy(String? strategy) => switch (strategy) {
    'micro' => runTraceMicro,
    'rolling_summary' => runTraceSummary,
    'none' => runTraceUnchanged,
    null => runTraceCompact,
    _ => strategy,
  };
}
