import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/features/runs/widgets/composer_add_menu.dart';
import 'package:zora_flutter/theme.dart';

void main() {
  testWidgets('plus opens above the composer and routes all three actions', (
    tester,
  ) async {
    final actions = <String>[];
    var imageMode = false;
    await tester.pumpWidget(
      ShadApp(
        theme: ZoraTheme.lightTheme,
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomLeft,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: StatefulBuilder(
                builder: (context, setState) => ComposerAddMenu(
                  onUploadImage: () => actions.add('image'),
                  onAttachFile: () => actions.add('file'),
                  imageMode: imageMode,
                  onToggleImageMode: () => setState(() {
                    imageMode = !imageMode;
                    actions.add(imageMode ? 'generate' : 'exit');
                  }),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final trigger = find.byType(IconButton);
    final items = find.byType(MenuItemButton);
    final anchor = tester.getRect(trigger);
    expect(anchor.size, const Size.square(32));
    expect(find.byIcon(LucideIcons.plus), findsOneWidget);
    expect(items, findsNothing);
    Future<void> toggle() async {
      await tester.tap(trigger);
      await tester.pumpAndSettle();
    }

    await toggle();
    expect(items, findsNWidgets(3));
    expect(tester.getRect(items.first).left, closeTo(anchor.left + 6, 1));
    expect(tester.getRect(items.last).bottom, closeTo(anchor.top - 14, 1));
    expect(tester.getSize(items.first).width, closeTo(164, 1));
    expect(
      tester.widget<AnimatedRotation>(find.byType(AnimatedRotation)).turns,
      .125,
    );
    await toggle();
    expect(items, findsNothing);
    await toggle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(items, findsNothing);
    await toggle();
    await tester.tapAt(const Offset(300, 220));
    await tester.pumpAndSettle();
    expect(items, findsNothing);
    expect(actions, isEmpty);
    for (final title in ['上传图片', '添加文件附件', '生成图片', '退出生图直连']) {
      await toggle();
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
      expect(items, findsNothing);
      expect(
        tester.widget<AnimatedRotation>(find.byType(AnimatedRotation)).turns,
        0,
      );
    }
    expect(actions, ['image', 'file', 'generate', 'exit']);
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets(
      'mouse-opened add menu keeps the close icon visible in $mode',
      (tester) async {
        final boundary = GlobalKey();
        await tester.pumpWidget(
          ShadApp(
            theme: ZoraTheme.lightTheme,
            darkTheme: ZoraTheme.darkTheme,
            themeMode: mode,
            materialThemeBuilder: ZoraTheme.buildMaterialTheme,
            home: Scaffold(
              body: Center(
                child: RepaintBoundary(
                  key: boundary,
                  child: ComposerAddMenu(
                    onUploadImage: () {},
                    onAttachFile: () {},
                    onToggleImageMode: () {},
                    imageMode: false,
                  ),
                ),
              ),
            ),
          ),
        );
        final button = find.byType(IconButton);
        final center = tester.getCenter(button);
        final mouse = await tester.createGesture(
          kind: ui.PointerDeviceKind.mouse,
        );
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);
        await mouse.moveTo(center);
        await tester.pumpAndSettle();
        await mouse.down(center);
        await tester.pump();
        await mouse.up();
        await tester.pumpAndSettle();
        expect(find.text('上传图片'), findsOneWidget);
        for (final point in [
          center,
          center + const Offset(64, 0),
          tester.getCenter(find.text('上传图片')),
        ]) {
          await mouse.moveTo(point);
          await tester.pumpAndSettle();

          // Sample inside the circle, outside the rotated glyph. The ink layer
          // can obscure the icon even when the declared background is correct.
          final repaint = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(boundary),
          );
          final background = await tester.runAsync(() async {
            final image = await repaint.toImage();
            try {
              final data = await image.toByteData(
                format: ui.ImageByteFormat.rawRgba,
              );
              final pixel = (16 * image.width + 3) * 4;
              return Color.fromARGB(
                255,
                data!.getUint8(pixel),
                data.getUint8(pixel + 1),
                data.getUint8(pixel + 2),
              );
            } finally {
              image.dispose();
            }
          });
          final ink = IconTheme.of(
            tester.element(find.byIcon(LucideIcons.plus)),
          ).color!;
          expect(
            (background!.computeLuminance() - ink.computeLuminance()).abs(),
            greaterThan(.35),
            reason: 'Background $background must contrast with icon $ink',
          );
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );
  }
}
