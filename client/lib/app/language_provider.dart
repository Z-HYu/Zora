import 'package:flutter/widgets.dart';
import 'package:i18n/i18n.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

part 'language_provider.g.dart';

/// Persist the user's choice separately from the currently resolved locale.
enum AppLanguage { system, zh, en }

typedef LanguageState = ({AppLanguage preference, Locale locale});

/// Uses the first supported system language. Regional variants share a catalog.
Locale resolveLanguage(AppLanguage language, List<Locale> system) {
  if (language != AppLanguage.system) return Locale(language.name);
  for (final locale in system) {
    if (locale.languageCode == 'zh' || locale.languageCode == 'en') {
      return Locale(locale.languageCode);
    }
  }
  return const Locale('en');
}

/// The application root supplies preferences before the first connection.
/// Standalone widget hosts without application storage retain the legacy locale.
@Riverpod(keepAlive: true)
class LanguageSettings extends _$LanguageSettings with WidgetsBindingObserver {
  LanguageSettings([this._preferences]);

  static const preferenceKey = 'app_language';
  final SharedPreferences? _preferences;

  @override
  LanguageState build() {
    final prefs = _preferences;
    if (prefs == null) {
      return (preference: AppLanguage.zh, locale: const Locale('zh'));
    }
    final binding = WidgetsBinding.instance;
    binding.addObserver(this);
    ref.onDispose(() => binding.removeObserver(this));
    final language = switch (prefs.getString(preferenceKey)) {
      'en' => AppLanguage.en,
      'zh' => AppLanguage.zh,
      _ => AppLanguage.system,
    };
    return (preference: language, locale: _resolve(language));
  }

  Locale _resolve(AppLanguage language) => resolveLanguage(
    language,
    WidgetsBinding.instance.platformDispatcher.locales,
  );

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (state.preference != AppLanguage.system) return;
    state = (
      preference: AppLanguage.system,
      locale: _resolve(AppLanguage.system),
    );
  }

  /// Applies the preference immediately, without replacing the active transport.
  Future<void> select(AppLanguage language) async {
    if (state.preference == language) return;
    state = (preference: language, locale: _resolve(language));
    await _preferences?.setString(preferenceKey, language.name);
  }
}

/// Provides the same catalog to non-widget presentation logic.
@Riverpod(keepAlive: true)
AppLocalizations appStrings(Ref ref) =>
    lookupAppLocalizations(ref.watch(languageSettingsProvider).locale);
