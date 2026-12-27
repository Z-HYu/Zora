import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/app/app_bootstrap.dart';
import 'package:zora_flutter/app/language_provider.dart';
import 'package:zora_flutter/main.dart' as app;

import '../support/fake_agent_transport.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('both catalogs cover the same keys and no translation is empty', () {
    Set<String> keys(String locale) {
      final arb = jsonDecode(
        File('lib/l10n/app_$locale.arb').readAsStringSync(),
      ) as Map<String, dynamic>;
      arb.removeWhere((key, _) => key.startsWith('@'));
      for (final entry in arb.entries) {
        expect((entry.value as String).trim(), isNotEmpty, reason: entry.key);
      }
      return arb.keys.toSet();
    }

    expect(keys('zh'), keys('en'));
  });

  test('system choice supports regional tags and falls back to English', () {
    expect(
      resolveLanguage(AppLanguage.system, const [
        Locale('ja'),
        Locale('zh', 'TW'),
        Locale('en'),
      ]),
      const Locale('zh'),
    );
    expect(
      resolveLanguage(AppLanguage.system, const [Locale('ja')]),
      const Locale('en'),
    );
    expect(
      resolveLanguage(AppLanguage.en, const [Locale('zh')]),
      const Locale('en'),
    );
  });

  testWidgets('compact navigation follows the chosen language', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    SharedPreferences.setMockInitialValues({
      LanguageSettings.preferenceKey: 'en',
    });
    final bootstrap = AppBootstrap.initialize(
      prefs: await SharedPreferences.getInstance(),
      transport: FakeAgentTransport(),
      agentUrl: 'ws://fake',
    );
    addTearDown(bootstrap.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: bootstrap.container,
        child: const app.MyApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('New chat'), findsWidgets);
    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('简体中文'));
    await tester.tap(find.text('简体中文'));
    await tester.pumpAndSettle();
    expect(find.text('设置'), findsWidgets);
    expect(find.text('新对话'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'changing language in General updates the app and next commands without reconnecting',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1400, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final platform = tester.binding.platformDispatcher;
      platform.localesTestValue = const [Locale('en', 'US')];
      addTearDown(platform.clearLocalesTestValue);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final transport = FakeAgentTransport();
      final bootstrap = AppBootstrap.initialize(
        prefs: prefs,
        transport: transport,
        agentUrl: 'ws://fake',
      );
      addTearDown(bootstrap.dispose);
      expect(transport.locale, 'en');
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: bootstrap.container,
          child: const app.MyApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Settings').first);
      await tester.pumpAndSettle();
      expect(find.text('General settings'), findsOneWidget);
      await tester.tap(find.text('简体中文'));
      await tester.pumpAndSettle();
      expect(find.text('通用常规设置'), findsOneWidget);
      expect(find.text('跟随系统'), findsOneWidget);
      expect(transport.locale, 'zh');
      expect(prefs.getString(LanguageSettings.preferenceKey), 'zh');
      expect(bootstrap.container.read(appStringsProvider).appLanguage, '语言');

      final other = FakeAgentTransport();
      final restored = AppBootstrap.initialize(
        prefs: prefs,
        transport: other,
        agentUrl: 'ws://second',
      );
      addTearDown(restored.dispose);
      expect(other.locale, 'zh');
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(find.text('Language'), findsOneWidget);
      expect(transport.locale, 'en');
      platform.localesTestValue = const [Locale('zh', 'CN')];
      await tester.pumpAndSettle();
      expect(transport.locale, 'en');
      await tester.tap(find.text('System default'));
      await tester.pumpAndSettle();
      expect(transport.locale, 'zh');
      platform.localesTestValue = const [Locale('en', 'GB')];
      await tester.pumpAndSettle();
      expect(transport.locale, 'en');
      expect(other.locale, 'zh');
      expect(transport.connectCalls, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
