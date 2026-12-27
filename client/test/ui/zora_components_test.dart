import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/theme.dart';
import 'package:zora_flutter/ui/components/components.dart';
import 'package:zora_flutter/ui/components/gallery.dart';

void main() {
  Widget host(Widget child) => ShadApp(
    theme: ZoraTheme.lightTheme,
    materialThemeBuilder: ZoraTheme.buildMaterialTheme,
    home: Scaffold(body: Center(child: child)),
  );

  testWidgets(
    'standard buttons handle disabled, loading and re-enabled actions',
    (tester) async {
      var count = 0;
      Widget action({bool enabled = true, bool busy = false}) => host(
        ZoraButton(
          loading: busy,
          onPressed: enabled ? () => count++ : null,
          child: const Text('保存'),
        ),
      );
      await tester.pumpWidget(action());
      final button = find.byType(FilledButton);
      final style = tester.widget<FilledButton>(button).style!;
      expect(style.backgroundColor!.resolve({}), const Color(0xff4b6649));
      expect(
        style.backgroundColor!.resolve({WidgetState.hovered}),
        const Color(0xff3e553c),
      );
      expect(style.shape!.resolve({}), isA<StadiumBorder>());
      await tester.tap(button);
      await tester.pumpWidget(action(enabled: false));
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      await tester.pumpWidget(action(busy: true));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      await tester.pumpWidget(action());
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(count, 2);
    },
  );

  testWidgets(
    'field colors, shape and input validation follow the Sage theme',
    (tester) async {
      await tester.pumpWidget(
        host(
          const Column(
            children: [
              ZoraField(kind: ZoraFieldKind.search, hint: '查找'),
              ZoraField(error: '格式错误'),
              ZoraField(kind: ZoraFieldKind.multiline),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final inputs = tester
          .widgetList<TextField>(find.byType(TextField))
          .toList();
      final search = inputs.first.decoration!;
      expect(
        (search.enabledBorder! as OutlineInputBorder).borderRadius,
        BorderRadius.circular(999),
      );
      expect(search.focusedBorder!.borderSide.color, const Color(0xff4b6649));
      expect(find.text('格式错误'), findsOneWidget);
      expect(inputs.last.minLines, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'desktop gallery changes controls, chips, tabs and popover and can reset',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.binding.platformDispatcher.localesTestValue = const [Locale('zh')];
      addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
      await tester.pumpWidget(desktopComponents());
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('保留日志'));
      await tester.tap(find.text('云端容器'));
      await tester.tap(find.text('人工审批'));
      await tester.tap(find.text('日志'));
      await tester.tap(find.text('待审批 (7)'));
      await tester.tap(find.byTooltip('移除'));
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        tester.widgetList<Checkbox>(find.byType(Checkbox)).elementAt(1).value,
        isTrue,
      );
      expect(
        tester
            .widget<RadioGroup<String>>(find.byType(RadioGroup<String>))
            .groupValue,
        'cloud',
      );
      expect(
        tester
            .widget<ZoraSegments<String>>(find.byType(ZoraSegments<String>))
            .value,
        'logs',
      );
      expect(
        tester
            .widget<ZoraFilterChip>(find.widgetWithText(ZoraFilterChip, '人工审批'))
            .selected,
        isTrue,
      );
      expect(find.text('README.md'), findsNothing);
      await tester.tap(find.text('Popover 菜单'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.text('选择附件'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.widgetWithText(ZoraMenuTrigger, '选择附件'), findsOneWidget);
      await tester.tap(find.text('重置交互状态'));
      await tester.pump();
      expect(find.text('README.md'), findsOneWidget);
      expect(find.text('Popover 菜单'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('compact dark gallery wraps groups without overflow', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(340, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.binding.platformDispatcher.localesTestValue = const [Locale('en')];
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(compactComponents());
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      ShadTheme.of(
        tester.element(find.byType(ZoraComponentGallery)),
        listen: false,
      ).brightness,
      Brightness.dark,
    );
    await tester.ensureVisible(find.text('Popover menu'));
    await tester.pump();
    expect(find.text('Popover menu').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
