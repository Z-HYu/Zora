import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/app/theme_provider.dart';
import 'package:zora_flutter/features/runs/run_page.dart';
import 'package:zora_flutter/features/skills/skills_page.dart';
import 'package:zora_flutter/main.dart' as app;
import 'package:zora_flutter/theme.dart';
import 'package:zora_flutter/ui/components/components.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('default light and dark palettes retain the Sage tokens', () {
    expect(ZoraTheme.darkTheme.brightness, Brightness.dark);
    final colors = ZoraTheme.lightTheme.colorScheme;
    expect(colors.primary, const Color(0xff4b6649));
    expect(colors.card, const Color(0xfff7f9f5));
    expect(colors.muted, const Color(0xffe6eae1));
    expect(colors.accent, const Color(0xffc5d9c0));
    expect(colors.border, const Color(0xffd5ddd0));
  });

  testWidgets('home and skills share the chosen palette across theme changes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1400, 840);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final dynamic = ColorScheme.fromSeed(seedColor: Colors.deepPurple);
    final prefs = await SharedPreferences.getInstance();
    final client = AgentClient();
    addTearDown(client.dispose);
    final container = ProviderContainer.test(
      overrides: [
        agentTransportProvider.overrideWithValue(client),
        sharedPreferencesProvider.overrideWithValue(prefs),
        themeImageLoaderProvider.overrideWithValue(
          (_) async => (
            light: dynamic,
            dark: ColorScheme.fromSeed(
              seedColor: Colors.deepPurple,
              brightness: Brightness.dark,
            ),
          ),
        ),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const app.MyApp()),
    );
    await tester.pumpAndSettle();

    void checkPalette(Type page, Color primary, Brightness brightness) {
      final context = tester.element(find.byType(page));
      final shad = ShadTheme.of(context, listen: false);
      expect(shad.colorScheme.primary, primary);
      expect(shad.brightness, brightness);
      expect(Theme.of(context).colorScheme.primary, primary);
      expect(Theme.of(context).brightness, brightness);
    }

    checkPalette(RunPage, const Color(0xff4b6649), Brightness.light);
    await container
        .read(themeSettingsProvider.notifier)
        .selectImage('test.png');
    await tester.pumpAndSettle();
    checkPalette(RunPage, dynamic.primary, Brightness.light);
    await tester.tap(find.text('技能管理'));
    await tester.pumpAndSettle();
    checkPalette(SkillsPage, dynamic.primary, Brightness.light);
    await tester.tap(find.byTooltip('系统设置'));
    await tester.pumpAndSettle();
    expect(find.text('已选图片: test.png'), findsOneWidget);
    final toggle = find.byWidgetPredicate(
      (widget) => widget is ZoraSwitch && widget.label == 'Material You 动态主题取色',
    );
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(prefs.getBool('use_material_you'), isFalse);
    expect(prefs.getString('user_image_path'), 'test.png');
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    checkPalette(SkillsPage, const Color(0xff4b6649), Brightness.light);
    await tester.tap(find.byTooltip('切换主题'));
    await tester.pumpAndSettle();
    checkPalette(
      SkillsPage,
      ZoraTheme.darkTheme.colorScheme.primary,
      Brightness.dark,
    );
    expect(prefs.getString('theme_mode'), 'dark');
    await tester.tap(find.text('返回主页'));
    await tester.pumpAndSettle();
    checkPalette(
      RunPage,
      ZoraTheme.darkTheme.colorScheme.primary,
      Brightness.dark,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
