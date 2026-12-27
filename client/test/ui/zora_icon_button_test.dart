import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/theme.dart';
import 'package:zora_flutter/ui/widgets/left_navigation_rail.dart';
import 'package:zora_flutter/ui/widgets/zora_icon_button.dart';

void main() {
  Widget wrap(Widget child, {ThemeMode mode = ThemeMode.light}) {
    return ShadApp(
      theme: ZoraTheme.lightTheme,
      darkTheme: ZoraTheme.darkTheme,
      materialThemeBuilder: ZoraTheme.buildMaterialTheme,
      themeMode: mode,
      home: Scaffold(body: Center(child: child)),
    );
  }

  test('ZoraTheme button themes use full pill border radius (999)', () {
    for (final theme in [ZoraTheme.lightTheme, ZoraTheme.darkTheme]) {
      expect(theme.primaryButtonTheme.decoration?.border?.radius, ZoraTheme.pillRadius);
      expect(theme.secondaryButtonTheme.decoration?.border?.radius, ZoraTheme.pillRadius);
      expect(theme.outlineButtonTheme.decoration?.border?.radius, ZoraTheme.pillRadius);
      expect(theme.ghostButtonTheme.decoration?.border?.radius, ZoraTheme.pillRadius);
      expect(theme.destructiveButtonTheme.decoration?.border?.radius, ZoraTheme.pillRadius);
      expect(theme.linkButtonTheme.decoration?.border?.radius, ZoraTheme.pillRadius);
    }
  });

  testWidgets('ZoraIconButton idle bg uses non-black transparent accent and tints on hover',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(
        ZoraIconButton(
          icon: Icons.settings_outlined,
          onPressed: () {},
        ),
      ),
    );

    final containerFinder = find.descendant(
      of: find.byType(ZoraIconButton),
      matching: find.byType(AnimatedContainer),
    );
    expect(containerFinder, findsOneWidget);

    final initialBox =
        tester.widget<AnimatedContainer>(containerFinder).decoration!
            as BoxDecoration;
    final accent = ZoraTheme.lightTheme.colorScheme.accent;
    expect(initialBox.borderRadius, BorderRadius.circular(999));
    // Must not be 0x00000000 (black with 0 alpha) so lerping never flashes black.
    expect(initialBox.color!.a, 0);
    expect(initialBox.color!.r, closeTo(accent.r, 0.01));
    expect(initialBox.color!.g, closeTo(accent.g, 0.01));
    expect(initialBox.color!.b, closeTo(accent.b, 0.01));

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await tester.pump();
    await gesture.moveTo(tester.getCenter(find.byType(ZoraIconButton)));
    await tester.pumpAndSettle();

    final hoveredBox =
        tester.widget<AnimatedContainer>(containerFinder).decoration!
            as BoxDecoration;
    expect(hoveredBox.color!.a, closeTo(0.65, 0.02));
  });

  testWidgets(
      'LeftNavigationRail deactivation animates without interpolating through black',
      (WidgetTester tester) async {
    Widget buildRail({required bool settingsActive}) {
      return wrap(
        LeftNavigationRail(
          isHomeActive: !settingsActive,
          isSkillsActive: false,
          isSettingsActive: settingsActive,
          onHomeTap: () {},
          onSkillsTap: () {},
          onSettingsTap: () {},
        ),
      );
    }

    await tester.pumpWidget(buildRail(settingsActive: true));
    await tester.pumpAndSettle();

    // Simulate closing the settings dialog.
    await tester.pumpWidget(buildRail(settingsActive: false));
    await tester.pump(const Duration(milliseconds: 70));

    final settingsBtn = find.ancestor(
      of: find.byIcon(Icons.settings_outlined),
      matching: find.byType(ZoraIconButton),
    );
    expect(settingsBtn, findsOneWidget);

    // Check rendered physical container background at mid-animation.
    final renderedContainer = find.descendant(
      of: settingsBtn,
      matching: find.byType(Container),
    );
    final boxes = tester
        .widgetList<Container>(renderedContainer)
        .map((c) => c.decoration)
        .whereType<BoxDecoration>()
        .toList();
    expect(boxes, isNotEmpty);

    final midColor = boxes.first.color!;
    final accent = ZoraTheme.lightTheme.colorScheme.accent;
    expect(midColor.r, closeTo(accent.r, 0.02));
    expect(midColor.g, closeTo(accent.g, 0.02));
    expect(midColor.b, closeTo(accent.b, 0.02));
  });
}
