import 'package:flutter/widgets.dart';

import 'src/generated/app_localizations.dart';
import 'src/generated/app_localizations_zh.dart';

export 'src/generated/app_localizations.dart';
export 'src/generated/app_localizations_en.dart';
export 'src/generated/app_localizations_zh.dart';

/// Standalone widgets and legacy hosts may omit the application delegates.
final AppLocalizations defaultStrings = AppLocalizationsZh();

extension ZoraStrings on BuildContext {
  /// Subscribes to locale changes in the enclosing application.
  AppLocalizations get l10n => AppLocalizations.of(this) ?? defaultStrings;
}
