import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:i18n/i18n.dart';

void main() {
  test('both ARBs declare the same nonempty messages', () {
    Set<String> resources(String locale) {
      final arb = jsonDecode(
        File('arb/app_$locale.arb').readAsStringSync(),
      ) as Map<String, dynamic>;
      expect(arb['@@locale'], locale);
      arb.removeWhere((key, _) => key.startsWith('@'));
      for (final entry in arb.entries) {
        expect((entry.value as String).trim(), isNotEmpty, reason: entry.key);
      }
      return arb.keys.toSet();
    }

    expect(resources('zh'), resources('en'));
  });

  test('Flutter and Runtime use the same messages and preserve user input', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final strings = lookupAppLocalizations(locale);
      final arb = jsonDecode(
        File('arb/app_${locale.languageCode}.arb').readAsStringSync(),
      ) as Map;
      expect(strings.appNewChat, arb['appNewChat']);
      expect(
        strings.runtimeHostModelMissing('{id}'),
        arb['runtimeHostModelMissing'],
      );
      expect(strings.runtimeHostLocalAdmin, arb['runtimeHostLocalAdmin']);
    }
    expect(AppLocalizationsEn().runToolSteps(1), '1 tool step');
    expect(AppLocalizationsEn().runToolSteps(2), '2 tool steps');
  });
}
