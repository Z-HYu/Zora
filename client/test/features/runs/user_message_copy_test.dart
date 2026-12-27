import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/features/runs/widgets/agui_stream_widgets.dart';
import 'package:zora_flutter/features/runs/widgets/timeline_builder.dart';
import 'package:zora_flutter/theme.dart';

void main() {
  Widget wrap(Widget child) => ShadApp(
    theme: ZoraTheme.lightTheme,
    home: Scaffold(
      body: SizedBox(width: 320, child: SingleChildScrollView(child: child)),
    ),
  );

  const attachment = MessageAttachment(name: 'notes.md', sizeLabel: '2 KB');
  final writes = <String>[];
  bool denyCopy = false;

  setUp(() {
    writes.clear();
    denyCopy = false;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        if (denyCopy) throw PlatformException(code: 'denied');
        writes.add(call.arguments['text'] as String);
      }
      if (call.method == 'Clipboard.hasStrings') return {'value': false};
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
  });

  testWidgets(
    'copies only the selected message body with original whitespace',
    (tester) async {
      const body = '第一行\n  第二行 🚀  ';
      await tester.pumpWidget(
        wrap(
          const Column(
            children: [
              AgUiUserBubble(text: '上条消息', timeLabel: '19:18'),
              AgUiUserBubble(
                text: body,
                timeLabel: '19:19',
                isRemote: true,
                attachments: [attachment],
              ),
              AgUiUserBubble(
                text: '',
                timeLabel: '19:20',
                attachments: [attachment],
              ),
            ],
          ),
        ),
      );
      expect(find.byTooltip('复制消息'), findsNWidgets(2));
      await tester.tap(find.byTooltip('复制消息').last);
      await tester.pumpAndSettle();
      expect(writes, [body]);
      expect(find.text('消息已复制'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'dragging across part of a sent message copies just the selection',
    (tester) async {
      const text = 'hello world again';
      await tester.pumpWidget(
        wrap(const AgUiUserBubble(text: text, timeLabel: '20:15')),
      );
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.text(text), matching: find.byType(RichText)),
      );
      final box = paragraph
          .getBoxesForSelection(
            const TextSelection(baseOffset: 6, extentOffset: 11),
          )
          .single
          .toRect();
      final start = paragraph.localToGlobal(
        box.centerLeft + const Offset(1, 0),
      );
      final end = paragraph.localToGlobal(box.centerRight - const Offset(1, 0));
      final mouse = await tester.startGesture(
        start,
        kind: PointerDeviceKind.mouse,
      );
      await mouse.moveTo(end);
      await mouse.up();
      await tester.pumpAndSettle();
      final modifier = defaultTargetPlatform == TargetPlatform.macOS
          ? LogicalKeyboardKey.metaLeft
          : LogicalKeyboardKey.controlLeft;
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(modifier);
      await tester.pump();
      expect(writes, ['world']);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.macOS,
      TargetPlatform.windows,
    }),
  );

  testWidgets('clipboard rejection shows an error without reporting success', (
    tester,
  ) async {
    denyCopy = true;
    await tester.pumpWidget(
      wrap(const AgUiUserBubble(text: '内容', timeLabel: '20:15')),
    );
    await tester.tap(find.byTooltip('复制消息'));
    await tester.pumpAndSettle();
    expect(writes, isEmpty);
    expect(find.text('消息已复制'), findsNothing);
    expect(find.text('复制失败，请重试'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });
}
