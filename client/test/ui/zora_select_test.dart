import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/theme.dart';
import 'package:zora_flutter/ui/components/fields.dart';

void main() {
  const key = ValueKey('select-trigger');
  final trigger = find.byKey(key);
  final items = find.byType(MenuItemButton);
  Widget app({bool enabled = true, bool dark = false}) {
    var selected = 'Claude';
    return ShadApp(
      theme: dark ? ZoraTheme.darkTheme : ZoraTheme.lightTheme,
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 240,
            child: StatefulBuilder(
              builder: (context, setState) => ZoraSelect<String>(
                inputKey: key,
                value: selected,
                options: const ['Claude', 'GPT', 'DeepSeek'],
                label: (v) => v,
                tag: (v) => v == 'Claude' ? '推荐' : '通用对话',
                recommended: (v) => v == 'Claude',
                onChanged: enabled
                    ? (v) => setState(() => selected = v!)
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('same-width popup, selection, tag and animated chevron', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    final box = tester.getRect(trigger);
    await tester.tap(trigger);
    await tester.pumpAndSettle();
    expect(items, findsNWidgets(3));
    final item = tester.getRect(items.first);
    expect(item.left, closeTo(box.left + 6, 1));
    expect(item.right, closeTo(box.right - 6, 1));
    expect(item.top, closeTo(box.bottom + 12, 1));
    expect(find.byIcon(LucideIcons.check), findsOneWidget);
    expect(
      tester.widget<AnimatedRotation>(find.byType(AnimatedRotation)).turns,
      .5,
    );
    await tester.tap(find.text('GPT'));
    await tester.pumpAndSettle();
    expect(items, findsNothing);
    expect(find.text('GPT'), findsOneWidget);
    expect(find.text('通用对话'), findsOneWidget);
    expect(
      tester.widget<AnimatedRotation>(find.byType(AnimatedRotation)).turns,
      0,
    );
    await tester.tap(trigger);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: items.at(1),
        matching: find.byIcon(LucideIcons.check),
      ),
      findsOneWidget,
    );
  });
  testWidgets('toggle, Escape and outside tap dismiss without changing value', (
    tester,
  ) async {
    await tester.pumpWidget(app(dark: true));
    for (var i = 0; i < 3; i++) {
      await tester.tap(trigger);
      await tester.pumpAndSettle();
      expect(items, findsNWidgets(3));
      if (i == 0) await tester.tap(trigger);
      if (i == 1) await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      if (i == 2) await tester.tapAt(const Offset(15, 15));
      await tester.pumpAndSettle();
      expect(items, findsNothing);
      expect(find.text('推荐'), findsOneWidget);
    }
    await tester.pumpWidget(app(enabled: false));
    await tester.tap(trigger);
    await tester.pumpAndSettle();
    expect(items, findsNothing);
  });
}
