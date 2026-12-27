import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/features/translation/translation_page.dart';
import 'package:zora_flutter/l10n/l10n.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the translator localizes its document and script but preserves protocol values', () async {
    final template = await rootBundle.loadString(
      'assets/plugins/translation.html',
    );
    for (final locale in AppLocalizations.supportedLocales) {
      final strings = lookupAppLocalizations(locale);
      final html = localizedTranslationPage(template, strings);
      expect(html, isNot(contains('{{')));
      expect(html, contains('<main lang="${locale.languageCode}">'));
      expect(
        html,
        contains('<option value="中文">${strings.translationChinese}</option>'),
      );
      expect(
        html,
        contains('<option value="英语">${strings.translationEnglish}</option>'),
      );
      final json = RegExp(r'const labels = (.+);').firstMatch(html)![1]!;
      final labels = jsonDecode(json) as Map<String, dynamic>;
      expect(labels['busy'], strings.translationBusy);
      expect(labels['timeout'], strings.translationTimeout);
      for (final reference in RegExp(r'labels\.(\w+)').allMatches(html)) {
        expect(labels, contains(reference[1]));
      }
    }
  });
}
