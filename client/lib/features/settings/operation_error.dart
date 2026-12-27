import 'package:i18n/i18n.dart';

/// Formats both legacy error strings and structured Runtime errors for
/// settings, device management, and skills. Preserve provider diagnostics.
String operationError(AppLocalizations strings, Map payload, String fallback) {
  final error = payload['error'];
  final detail = error is Map ? error : payload;
  final code = detail['code'];
  final message = detail['message'] ?? payload['message'] ?? error;
  final label = switch ((code ?? message).toString().toLowerCase()) {
    'local_admin_required' => strings.runtimeHostLocalAdmin,
    'not_authenticated' => strings.runtimeHostNotAuthenticated,
    'not_paired' || 'unknown_token' => strings.runtimeHostPairRequired,
    'command_outcome_unknown' => strings.runtimeHostOutcome,
    _ => null,
  };
  if (label != null) return label;
  final text = message is String && message.trim().isNotEmpty
      ? message
      : fallback;
  return (error is Map || text == fallback) &&
          code is String &&
          code.isNotEmpty &&
          code != text
      ? strings.settingsOperationErrorCode(text, code)
      : text;
}
