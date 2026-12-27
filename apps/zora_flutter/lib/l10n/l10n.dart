import 'package:flutter/widgets.dart';

import 'app_localizations.dart';
import 'app_localizations_zh.dart';

export 'app_localizations.dart';
export 'app_localizations_zh.dart';

/// Standalone widgets and legacy hosts may omit the application delegates.
final AppLocalizations defaultStrings = AppLocalizationsZh();

extension ZoraStrings on BuildContext {
  /// Subscribes to locale changes in the enclosing application.
  AppLocalizations get l10n => AppLocalizations.of(this) ?? defaultStrings;
}
